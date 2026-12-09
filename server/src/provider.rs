use std::fmt;
use std::sync::Arc;

use async_trait::async_trait;
use axum::http::HeaderMap;

use crate::auth::AppState;
use crate::config::Config;
use crate::model::ProviderAccount;
use crate::store::{Db, DbError};

pub const AUTH_REQUIRED: &str = "auth_required";
pub const PROVIDER_ACCOUNT_REQUIRED: &str = "provider_account_required";
pub const UNKNOWN_PROVIDER_ACCOUNT: &str = "unknown_provider_account";
pub const PROVIDER_STORAGE: &str = "provider_storage";

#[derive(Debug)]
pub struct ProviderError(pub &'static str);

impl fmt::Display for ProviderError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}", self.0)
    }
}

impl std::error::Error for ProviderError {}

pub type ProviderResult<T> = Result<T, ProviderError>;

#[async_trait]
pub trait ProviderService: Send + Sync {
    fn kind(&self) -> &'static str;
    fn configured(&self, cfg: &Config) -> bool;
    fn auth_url(&self, cfg: &Config, state: &str, redirect: &str) -> String;
    fn redirect_uri(&self, cfg: &Config, headers: &HeaderMap) -> String;
    async fn complete_oauth(
        &self,
        state: &Arc<AppState>,
        user_id: &str,
        code: &str,
        redirect: &str,
    ) -> ProviderResult<ProviderAccount>;
    async fn access_token(
        &self,
        state: &Arc<AppState>,
        account: &mut ProviderAccount,
    ) -> ProviderResult<String>;
    async fn revoke(&self, cfg: &Config, account: &ProviderAccount);
}

pub fn service(kind: &str) -> Option<&'static dyn ProviderService> {
    if kind == crate::youtube::KIND {
        Some(&crate::youtube::SERVICE)
    } else {
        None
    }
}

pub async fn select_account(
    db: &Arc<dyn Db>,
    user_id: &str,
    provider: &str,
    requested: &str,
) -> Result<Option<ProviderAccount>, &'static str> {
    if !requested.is_empty() {
        return match db.provider_account_by_id(requested).await {
            Ok(account) if account.user_id == user_id && account.provider == provider => {
                Ok(Some(account))
            }
            Ok(_) | Err(DbError::NotFound) => Err(UNKNOWN_PROVIDER_ACCOUNT),
            Err(_) => Err(PROVIDER_STORAGE),
        };
    }
    let accounts = db
        .provider_accounts_for(user_id, provider)
        .await
        .map_err(|_| PROVIDER_STORAGE)?;
    match accounts.len() {
        0 => Ok(None),
        1 => Ok(accounts.into_iter().next()),
        _ => Err(PROVIDER_ACCOUNT_REQUIRED),
    }
}
