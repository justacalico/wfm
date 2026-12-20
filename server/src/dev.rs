use std::path::{Path, PathBuf};
use std::sync::Arc;

use sha2::{Digest, Sha256};

use crate::auth::AppState;
use crate::files;
use crate::model::{
    self, Announcement, AnnouncementComment, Assignment, AssignmentCopy, Class, Folder, InviteCode,
    ProgressItem, Project, ProjectLink, ProjectShare, RenderJob, Role, User,
};
use crate::store::Db;

pub const SEEDED_DIR: &str = "wfm-dev";
pub const EMPTY_DIR: &str = "wfm-dev-none";
pub const PASSWORD: &str = "devpass1";
pub const INVITE_CODE: &str = "film1-join";
pub const LINK_TOKEN: &str = "dev-riverside";

const POSTER_PNG: &[u8] = &[
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4,
    0x89, 0x00, 0x00, 0x00, 0x0a, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae,
    0x42, 0x60, 0x82,
];

const ACCOUNTS: &str = concat!(
    "  owner     Avery Cole      owner\n",
    "  admin     Jordan Hale     admin\n",
    "  maya      Maya Chen       teacher, Film 1\n",
    "  luis      Luis Ortega     teacher, Film 2\n",
    "  sam       Sam Patel       mod\n",
    "  alex      Alex Rivera     student, Film 1\n",
    "  jordan    Jordan Blake    student, Film 1\n",
    "  riley     Riley Nguyen    student, Film 2\n",
    "  casey     Casey Brooks    student, Film 1, disabled"
);

pub enum Seed {
    Created,
    Present,
    Foreign,
}

pub fn listen_url(addr: &str) -> String {
    if let Ok(sock) = addr.parse::<std::net::SocketAddr>() {
        let ip = if sock.ip().is_unspecified() {
            "127.0.0.1".to_string()
        } else {
            sock.ip().to_string()
        };
        return format!("http://{ip}:{}", sock.port());
    }
    let port = addr.trim().trim_start_matches(':');
    format!("http://127.0.0.1:{port}")
}

pub fn print_ready(addr: &str, data: &Path, seed: Seed) {
    let url = listen_url(addr);
    match seed {
        Seed::Created => eprintln!("wfm dev: created sample data in {}", data.display()),
        Seed::Present => eprintln!("wfm dev: using sample data in {}", data.display()),
        Seed::Foreign => {
            eprintln!(
                "wfm dev: {} already has an owner. Delete that folder to load the sample school.",
                data.display()
            );
            eprintln!("open {url}");
            return;
        }
    }
    eprintln!("open {url}");
    eprintln!("password for every account: {PASSWORD}");
    eprintln!("{ACCOUNTS}");
    eprintln!("invite  {url}/app/invite/{INVITE_CODE}");
    eprintln!("link    {url}/app/link/{LINK_TOKEN}");
}

pub fn print_empty(addr: &str, data: &Path) {
    eprintln!("wfm dev: empty database in {}", data.display());
    eprintln!("open {} and create the owner", listen_url(addr));
    eprintln!("delete that folder to start over");
}

pub async fn ensure_seeded(db: &Arc<dyn Db>, media: &Path) -> Result<Seed, String> {
    if fail(db.owner_count().await)? > 0 {
        return match db.user_by_name("owner").await {
            Ok((user, _)) if user.role == Role::Owner => Ok(Seed::Present),
            _ => Ok(Seed::Foreign),
        };
    }
    seed(db, media).await?;
    Ok(Seed::Created)
}

fn fail<T, E: ToString>(r: Result<T, E>) -> Result<T, String> {
    r.map_err(|e| e.to_string())
}

fn child_lineage(parent: &User) -> String {
    format!("{}{}/", parent.lineage, parent.id)
}

fn account(
    username: &str,
    display_name: &str,
    role: Role,
    created_by: &str,
    lineage: &str,
    class_id: &str,
    student_id: &str,
    note: &str,
    quota_bytes: i64,
    disabled: bool,
    created_at: i64,
) -> User {
    User {
        id: model::new_id(),
        username: username.to_string(),
        display_name: display_name.to_string(),
        role,
        role_name: role.as_str().to_string(),
        student_id: student_id.to_string(),
        note: note.to_string(),
        disabled,
        avatar: String::new(),
        quota_bytes,
        created_by: created_by.to_string(),
        class_id: class_id.to_string(),
        lineage: lineage.to_string(),
        created_at,
        last_login: 0,
    }
}

fn school_class(owner: &User, name: &str, ts: i64) -> Class {
    Class {
        id: model::new_id(),
        owner_id: owner.id.clone(),
        name: name.to_string(),
        unmanaged: false,
        members: 0,
        teachers: 0,
        created_at: ts,
    }
}

fn folder(owner: &User, name: &str, parent_id: &str, ts: i64) -> Folder {
    Folder {
        id: model::new_id(),
        owner_id: owner.id.clone(),
        name: name.to_string(),
        parent_id: parent_id.to_string(),
        created_at: ts,
    }
}

fn project(owner: &User, name: &str, folder_id: &str, ts: i64) -> Project {
    let id = model::new_id();
    Project {
        id: id.clone(),
        owner_id: owner.id.clone(),
        name: name.to_string(),
        display_name: name.to_string(),
        dir: files::rel_project_dir(&owner.username, &owner.id, name, &id),
        folder_id: folder_id.to_string(),
        created_at: ts,
        last_activity: ts,
        pinned: false,
        template: false,
        status: "draft".into(),
        submitted_at: 0,
        reviewed_by: String::new(),
        submit_allowed: false,
        submission_export_path: String::new(),
        final_state: String::new(),
        final_at: 0,
        final_export_path: String::new(),
        final_reviewed_by: String::new(),
    }
}

fn step(title: &str, done: bool, children: Vec<ProgressItem>) -> ProgressItem {
    ProgressItem {
        id: model::new_id(),
        title: title.to_string(),
        done,
        children,
    }
}

fn progress_json(items: Vec<ProgressItem>) -> String {
    serde_json::to_string(&serde_json::json!({ "items": items }))
        .unwrap_or_else(|_| "{\"items\":[]}".into())
}

fn lay_out(media: &Path, dir: &str) -> Result<(), String> {
    for name in files::PROJECT_FOLDERS {
        std::fs::create_dir_all(media.join(dir).join(name)).map_err(|e| e.to_string())?;
    }
    Ok(())
}

fn write_cas(media: &Path, bytes: &[u8]) -> Result<(String, u64), String> {
    let hash = hex::encode(Sha256::digest(bytes));
    let path = media.join(crate::cas::object_key(&hash));
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    }
    std::fs::write(path, bytes).map_err(|e| e.to_string())?;
    Ok((hash, bytes.len() as u64))
}

async fn put_file(
    db: &Arc<dyn Db>,
    media: &Path,
    project_id: &str,
    path: &str,
    bytes: &[u8],
    ts: i64,
) -> Result<(), String> {
    let (hash, size) = write_cas(media, bytes)?;
    let rev = hash[..12].to_string();
    fail(
        db.file_ref_put(project_id, path, &hash, size, ts, &rev, false)
            .await,
    )
}

async fn store_project(db: &Arc<dyn Db>, media: &Path, project: &Project) -> Result<(), String> {
    fail(db.create_project(project).await)?;
    lay_out(media, &project.dir)?;
    fail(db.cas_migration_mark(&project.id, project.created_at).await)
}

async fn finish_job(
    db: &Arc<dyn Db>,
    project: &Project,
    user: &User,
    status: &str,
    error: &str,
    output_name: &str,
    output_path: &str,
    ts: i64,
) -> Result<(), String> {
    let job = RenderJob {
        id: model::new_id(),
        project_id: project.id.clone(),
        user_id: user.id.clone(),
        status: "queued".into(),
        status_text: String::new(),
        mode: "server".into(),
        spec: "{}".into(),
        output_name: output_name.to_string(),
        output_path: String::new(),
        output_id: String::new(),
        progress: 0.0,
        error: String::new(),
        worker: String::new(),
        attempts: 0,
        created_at: ts,
        finished_at: 0,
    };
    fail(db.job_create(&job).await)?;
    fail(
        db.job_finish(&job.id, "", status, error, ts, output_path, "")
            .await,
    )?;
    let saved = fail(db.job_by_id(&job.id).await)?;
    if saved.status != status {
        return Err(format!("render job {} stayed {}", job.id, saved.status));
    }
    Ok(())
}

fn night_market_outline() -> &'static str {
    "Night Market\nA short about two friends closing a food stall.\n\n1. Opening the stall\n2. The rush\n3. Packing up\n"
}

async fn seed(db: &Arc<dyn Db>, media: &Path) -> Result<(), String> {
    let now = AppState::now();
    let day = 86_400;
    let hash = crate::auth::hash_password(PASSWORD)?;
    let owner = account(
        "owner",
        "Avery Cole",
        Role::Owner,
        "",
        "/",
        "",
        "",
        "",
        0,
        false,
        now - 40 * day,
    );
    if !fail(db.create_owner(&owner, &hash).await)? {
        return Err("owner already exists".into());
    }
    let owner_line = child_lineage(&owner);
    let admin = account(
        "admin",
        "Jordan Hale",
        Role::Admin,
        &owner.id,
        &owner_line,
        "",
        "",
        "",
        0,
        false,
        now - 30 * day,
    );
    let maya = account(
        "maya",
        "Maya Chen",
        Role::Teacher,
        &owner.id,
        &owner_line,
        "",
        "",
        "",
        0,
        false,
        now - 30 * day,
    );
    let luis = account(
        "luis",
        "Luis Ortega",
        Role::Teacher,
        &owner.id,
        &owner_line,
        "",
        "",
        "",
        0,
        false,
        now - 28 * day,
    );
    for user in [&admin, &maya, &luis] {
        fail(db.create_user(user, &hash).await)?;
    }
    let film1 = school_class(&maya, "Film 1", now - 21 * day);
    let film2 = school_class(&luis, "Film 2", now - 21 * day);
    fail(db.create_class(&film1).await)?;
    fail(db.create_class(&film2).await)?;
    fail(
        db.class_teacher_add(&film1.id, &luis.id, now - 20 * day)
            .await,
    )?;

    let maya_line = child_lineage(&maya);
    let luis_line = child_lineage(&luis);
    let sam = account(
        "sam",
        "Sam Patel",
        Role::Mod,
        &maya.id,
        &maya_line,
        "",
        "",
        "",
        0,
        false,
        now - 18 * day,
    );
    let alex = account(
        "alex",
        "Alex Rivera",
        Role::Student,
        &maya.id,
        &maya_line,
        &film1.id,
        "S1001",
        "",
        5 * 1024 * 1024 * 1024,
        false,
        now - 18 * day,
    );
    let jordan = account(
        "jordan",
        "Jordan Blake",
        Role::Student,
        &maya.id,
        &maya_line,
        &film1.id,
        "S1002",
        "",
        0,
        false,
        now - 18 * day,
    );
    let casey = account(
        "casey",
        "Casey Brooks",
        Role::Student,
        &maya.id,
        &maya_line,
        &film1.id,
        "S1003",
        "inactive",
        0,
        true,
        now - 18 * day,
    );
    let riley = account(
        "riley",
        "Riley Nguyen",
        Role::Student,
        &luis.id,
        &luis_line,
        &film2.id,
        "S2001",
        "",
        0,
        false,
        now - 16 * day,
    );
    for user in [&sam, &alex, &jordan, &casey, &riley] {
        fail(db.create_user(user, &hash).await)?;
    }
    for user in [&owner, &maya, &alex, &jordan] {
        fail(db.touch_login(&user.id, now - day).await)?;
    }

    let spring = folder(&maya, "Spring", "", now - 14 * day);
    let assignments = folder(&maya, "Assignments", "", now - 14 * day);
    let personal = folder(&alex, "Personal", "", now - 12 * day);
    for item in [&spring, &assignments, &personal] {
        fail(db.create_folder(item).await)?;
    }

    let mut night = project(&maya, "Night Market", &spring.id, now - 12 * day);
    night.pinned = true;
    let mut template = project(&maya, "Short film template", "", now - 11 * day);
    template.template = true;
    let prompt = project(&maya, "Week 3 prompt", &assignments.id, now - 7 * day);
    let mut riverside = project(&alex, "Riverside", &personal.id, now - 9 * day);
    riverside.pinned = true;
    riverside.submit_allowed = true;
    let hallway = project(&alex, "Hallway", "", now - 6 * day);
    let week3_alex = project(&alex, "Week 3 short", "", now - 5 * day);
    let bus = project(&jordan, "Bus Stop", "", now - 8 * day);
    let week3_jordan = project(&jordan, "Week 3 cut", "", now - 4 * day);
    let rain = project(&riley, "Rain Window", "", now - 6 * day);
    for item in [
        &night,
        &template,
        &prompt,
        &riverside,
        &hallway,
        &week3_alex,
        &bus,
        &week3_jordan,
        &rain,
    ] {
        store_project(db, media, item).await?;
    }

    put_file(
        db,
        media,
        &night.id,
        "Script/outline.txt",
        night_market_outline().as_bytes(),
        night.created_at,
    )
    .await?;
    put_file(
        db,
        media,
        &night.id,
        "Script/scene-1.txt",
        b"INT. FOOD STALL - NIGHT\n\nMAYA counts the cash box. ALEX wipes the counter.\n",
        night.created_at,
    )
    .await?;
    put_file(
        db,
        media,
        &night.id,
        "Images/poster.png",
        POSTER_PNG,
        night.created_at,
    )
    .await?;
    put_file(
        db,
        media,
        &template.id,
        "Script/template-notes.txt",
        b"Start from the shot list. Keep the raw clips in Raw/A-Roll.\n",
        template.created_at,
    )
    .await?;
    put_file(
        db,
        media,
        &prompt.id,
        "Script/prompt.txt",
        b"Week 3: one location, under two minutes, no voiceover.\n",
        prompt.created_at,
    )
    .await?;
    put_file(
        db,
        media,
        &riverside.id,
        "Script/outline.txt",
        b"Riverside\nAlex and Jordan film the footbridge after class.\n",
        riverside.created_at,
    )
    .await?;
    put_file(
        db,
        media,
        &riverside.id,
        "Images/still.png",
        POSTER_PNG,
        riverside.created_at,
    )
    .await?;
    let export = b"Rough cut notes for the Week 3 assignment.\n";
    put_file(
        db,
        media,
        &week3_jordan.id,
        "Exports/week3.txt",
        export,
        week3_jordan.created_at,
    )
    .await?;
    put_file(
        db,
        media,
        &hallway.id,
        "Exports/hallway.txt",
        b"Final cut notes. Waiting on Maya.\n",
        hallway.created_at,
    )
    .await?;

    fail(
        db.set_project_status(&week3_jordan.id, "submitted", now - 2 * day, "")
            .await,
    )?;
    fail(
        db.set_project_submission_export(&week3_jordan.id, "Exports/week3.txt")
            .await,
    )?;
    fail(
        db.set_project_status(&rain.id, "reviewed", now - 3 * day, &luis.id)
            .await,
    )?;
    fail(
        db.set_project_final(&hallway.id, "final", now - day, "Exports/hallway.txt", "")
            .await,
    )?;

    let plan = step("Plan", true, vec![step("Write the script", true, vec![])]);
    let film = step(
        "Film",
        false,
        vec![step("Record the scenes", false, vec![])],
    );
    fail(
        db.project_progress_set(&riverside.id, &progress_json(vec![plan, film]), now - day)
            .await,
    )?;
    fail(
        db.progress_template_set(
            &maya.id,
            &progress_json(vec![
                step("Plan", false, vec![]),
                step("Film", false, vec![]),
                step("Edit", false, vec![]),
            ]),
            now - 10 * day,
        )
        .await,
    )?;

    let comment = model::new_id();
    fail(
        db.comment_add(
            &comment,
            &riverside.id,
            &maya.id,
            "Hold the wide shot longer before the cut to the water.",
            "",
            now - 2 * day,
        )
        .await,
    )?;
    fail(
        db.comment_add(
            &model::new_id(),
            &riverside.id,
            &alex.id,
            "I'll recut that tonight.",
            &comment,
            now - day,
        )
        .await,
    )?;
    fail(
        db.comment_add(
            &model::new_id(),
            &night.id,
            &alex.id,
            "Can we shoot the stall scene on Thursday?",
            "",
            now - 4 * day,
        )
        .await,
    )?;

    fail(
        db.share_upsert(&ProjectShare {
            id: model::new_id(),
            project_id: riverside.id.clone(),
            inviter_id: alex.id.clone(),
            invitee_id: jordan.id.clone(),
            level: "edit".into(),
            status: "accepted".into(),
            created_at: now - 3 * day,
            responded_at: now - 3 * day,
        })
        .await,
    )?;
    fail(
        db.share_upsert(&ProjectShare {
            id: model::new_id(),
            project_id: bus.id.clone(),
            inviter_id: jordan.id.clone(),
            invitee_id: alex.id.clone(),
            level: "view".into(),
            status: "pending".into(),
            created_at: now - day,
            responded_at: 0,
        })
        .await,
    )?;
    fail(db.auto_share_upsert(&maya.id, &alex.id, "view").await)?;
    let incoming = fail(db.auto_shares_for_invitee(&alex.id).await)?;
    let auto = incoming
        .iter()
        .find(|row| row.owner_username == "maya")
        .ok_or("missing auto share")?;
    if !fail(db.auto_share_respond(&auto.id, &alex.id, "accepted").await)? {
        return Err("auto share was not accepted".into());
    }
    fail(db.auto_share_upsert(&maya.id, &jordan.id, "edit").await)?;

    let assignment = Assignment {
        id: model::new_id(),
        project_id: prompt.id.clone(),
        teacher_id: maya.id.clone(),
        allow_withdraw: true,
        max_submissions: 3,
        due_at: now + 3 * day,
        hidden: false,
        locked: false,
        created_at: now - 5 * day,
    };
    fail(
        db.create_assignment(
            &assignment,
            &[
                AssignmentCopy {
                    project_id: week3_alex.id.clone(),
                    assignment_id: assignment.id.clone(),
                    student_id: alex.id.clone(),
                    submissions: 0,
                },
                AssignmentCopy {
                    project_id: week3_jordan.id.clone(),
                    assignment_id: assignment.id.clone(),
                    student_id: jordan.id.clone(),
                    submissions: 0,
                },
            ],
        )
        .await,
    )?;
    fail(db.bump_submissions(&week3_jordan.id).await)?;

    fail(
        db.invite_create(&InviteCode {
            id: model::new_id(),
            code_hash: model::token_hash(INVITE_CODE),
            created_by: maya.id.clone(),
            role: "student".into(),
            preset_username: String::new(),
            preset_name: String::new(),
            used_by: String::new(),
            used_at: 0,
            expires_at: now + 30 * day,
            revoked: false,
            created_at: now - day,
        })
        .await,
    )?;
    fail(
        db.invite_create(&InviteCode {
            id: model::new_id(),
            code_hash: model::token_hash("film1-old"),
            created_by: maya.id.clone(),
            role: "student".into(),
            preset_username: String::new(),
            preset_name: String::new(),
            used_by: String::new(),
            used_at: 0,
            expires_at: now + 30 * day,
            revoked: true,
            created_at: now - 10 * day,
        })
        .await,
    )?;
    fail(
        db.link_create(&ProjectLink {
            id: model::new_id(),
            token_hash: model::token_hash(LINK_TOKEN),
            project_id: riverside.id.clone(),
            scope: "project".into(),
            created_by: alex.id.clone(),
            created_at: now - day,
            expires_at: 0,
            revoked: false,
        })
        .await,
    )?;

    let studio = Announcement {
        id: model::new_id(),
        author_id: owner.id.clone(),
        title: "Studio hours this week".into(),
        body: "The lab is open Tuesday and Thursday after school. Sign the sheet on the door."
            .into(),
        comments_enabled: true,
        reactions_enabled: true,
        created_at: now - 2 * day,
        edited_at: 0,
    };
    let footage = Announcement {
        id: model::new_id(),
        author_id: maya.id.clone(),
        title: "Film 1 footage is due Friday".into(),
        body: "Turn in a cut from the Week 3 prompt, or leave a note if you need more time.".into(),
        comments_enabled: true,
        reactions_enabled: false,
        created_at: now - day,
        edited_at: 0,
    };
    fail(db.announcement_create(&studio).await)?;
    fail(db.announcement_create(&footage).await)?;
    fail(
        db.ann_comment_add(&AnnouncementComment {
            id: model::new_id(),
            announcement_id: studio.id.clone(),
            author_id: maya.id.clone(),
            author_username: String::new(),
            author_name: String::new(),
            body: "I'll post the room list tonight.".into(),
            created_at: now - day,
            edited_at: 0,
        })
        .await,
    )?;

    fail(
        db.notify(
            &maya.id,
            "submit",
            &serde_json::json!({
                "from": "jordan",
                "project": week3_jordan.id,
                "projectName": week3_jordan.display_name,
            })
            .to_string(),
            now - 2 * day,
        )
        .await,
    )?;
    fail(
        db.notify(
            &alex.id,
            "comment",
            &serde_json::json!({
                "from": "maya",
                "project": riverside.id,
                "projectName": riverside.display_name,
            })
            .to_string(),
            now - 2 * day,
        )
        .await,
    )?;
    fail(
        db.notify(
            &alex.id,
            "share_invite",
            &serde_json::json!({
                "from": "jordan",
                "project": bus.id,
                "projectName": bus.display_name,
            })
            .to_string(),
            now - day,
        )
        .await,
    )?;
    fail(
        db.notify(
            &luis.id,
            "co_teacher",
            &serde_json::json!({
                "class": film1.id,
                "className": film1.name,
                "from": "maya",
            })
            .to_string(),
            now - 20 * day,
        )
        .await,
    )?;
    fail(
        db.notify(
            &owner.id,
            "announcement",
            &serde_json::json!({
                "id": studio.id,
                "name": studio.title,
                "from": "owner",
            })
            .to_string(),
            now - 2 * day,
        )
        .await,
    )?;

    finish_job(
        db,
        &riverside,
        &alex,
        "done",
        "",
        "riverside.txt",
        "Script/outline.txt",
        now - 3 * day,
    )
    .await?;
    finish_job(
        db,
        &week3_jordan,
        &jordan,
        "failed",
        "sample render, no media attached",
        "week3.txt",
        "",
        now - 2 * day,
    )
    .await?;

    fail(
        db.audit(
            "account",
            &owner.id,
            &owner.username,
            "setup_owner",
            &owner.username,
            "",
            "/",
            now - 40 * day,
        )
        .await,
    )?;
    fail(
        db.audit(
            "account",
            &maya.id,
            &maya.username,
            "create_account",
            &alex.username,
            "role=student",
            &maya.lineage,
            now - 18 * day,
        )
        .await,
    )?;
    fail(
        db.audit(
            "project",
            &jordan.id,
            &jordan.username,
            "project_submit",
            &week3_jordan.display_name,
            "",
            &week3_jordan.id,
            now - 2 * day,
        )
        .await,
    )?;
    Ok(())
}

pub fn media_root(data_dir: &Path, media_path: &Option<PathBuf>) -> PathBuf {
    media_path.clone().unwrap_or_else(|| data_dir.join("media"))
}

#[cfg(test)]
mod tests {
    use super::*;

    struct DirGuard(PathBuf);
    impl Drop for DirGuard {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn listen_url_fills_in_a_host() {
        assert_eq!(listen_url("127.0.0.1:8080"), "http://127.0.0.1:8080");
        assert_eq!(listen_url(":9090"), "http://127.0.0.1:9090");
        assert_eq!(listen_url("0.0.0.0:8080"), "http://127.0.0.1:8080");
    }

    #[tokio::test]
    async fn existing_owner_is_left_alone() {
        let db = crate::store::sqlite::connect(":memory:").await.unwrap();
        let hash = crate::auth::hash_password("whatever1").unwrap();
        let user = account("pat", "Pat", Role::Owner, "", "/", "", "", "", 0, false, 1);
        assert!(db.create_owner(&user, &hash).await.unwrap());
        let media = PathBuf::from("/tmp/wfm-dev-seed-unused");
        assert!(matches!(
            ensure_seeded(&db, &media).await.unwrap(),
            Seed::Foreign
        ));
        assert_eq!(db.owner_count().await.unwrap(), 1);
        assert!(db.user_by_name("alex").await.is_err());
    }

    #[tokio::test]
    async fn sample_school_is_created_once() {
        let media = std::env::temp_dir().join(format!("wfm-dev-seed-{}", model::new_id()));
        std::fs::create_dir_all(&media).unwrap();
        let _guard = DirGuard(media.clone());
        let db = crate::store::sqlite::connect(":memory:").await.unwrap();
        assert!(matches!(
            ensure_seeded(&db, &media).await.unwrap(),
            Seed::Created
        ));

        let (owner, owner_hash) = db.user_by_name("owner").await.unwrap();
        assert_eq!(owner.role, Role::Owner);
        assert!(crate::auth::verify_password(&owner_hash, PASSWORD));
        let (alex, _) = db.user_by_name("alex").await.unwrap();
        assert_eq!(alex.role, Role::Student);
        assert_eq!(alex.quota_bytes, 5 * 1024 * 1024 * 1024);
        let (casey, _) = db.user_by_name("casey").await.unwrap();
        assert!(casey.disabled);
        let (maya, _) = db.user_by_name("maya").await.unwrap();
        let classes = db.classes_for(&maya).await.unwrap();
        let film1 = classes.iter().find(|c| c.name == "Film 1").unwrap();
        assert_eq!(film1.members, 3);
        assert_eq!(film1.teachers, 1);
        assert!(db
            .co_teaches(&film1.id, &db.user_by_name("luis").await.unwrap().0.id)
            .await
            .unwrap());

        let turned_in = db.turned_in_review(&maya).await.unwrap();
        assert!(turned_in.iter().any(|row| {
            row.student_username == "jordan" && row.status == "submitted" && !row.late
        }));
        let finals = db.final_cut_review(&maya).await.unwrap();
        assert!(finals
            .iter()
            .any(|row| row.project_name == "Hallway" && row.final_state == "final"));

        let mine = db.projects_by_owner(&alex.id).await.unwrap();
        let riverside = mine.iter().find(|p| p.name == "Riverside").unwrap();
        let outline = db
            .file_ref(&riverside.id, "Script/outline.txt")
            .await
            .unwrap()
            .unwrap();
        let stored = std::fs::read(media.join(crate::cas::object_key(&outline.hash))).unwrap();
        assert_eq!(stored.len() as u64, outline.size);
        assert!(stored.starts_with(b"Riverside"));
        let poster = db
            .file_ref(
                &db.projects_by_owner(&maya.id)
                    .await
                    .unwrap()
                    .iter()
                    .find(|p| p.name == "Night Market")
                    .unwrap()
                    .id,
                "Images/poster.png",
            )
            .await
            .unwrap()
            .unwrap();
        let png = std::fs::read(media.join(crate::cas::object_key(&poster.hash))).unwrap();
        assert_eq!(png, POSTER_PNG);
        assert!(media
            .join(&db.projects_by_owner(&maya.id).await.unwrap()[0].dir)
            .join("Raw/A-Roll")
            .is_dir());

        let invite = db
            .invite_by_hash(&model::token_hash(INVITE_CODE))
            .await
            .unwrap();
        assert!(invite.used_by.is_empty() && !invite.revoked);
        let link = db
            .link_by_hash(&model::token_hash(LINK_TOKEN))
            .await
            .unwrap();
        assert_eq!(link.project_id, riverside.id);
        assert_eq!(link.scope, "project");

        let news = db.announcements_list(&alex.id, 0, 20).await.unwrap();
        assert_eq!(news.len(), 2);
        assert!(news.iter().any(|a| a.comment_count == 1));
        let shares = db.shares_for_user(&alex.id).await.unwrap();
        assert!(shares.iter().any(|s| s.status == "pending"));
        let jobs = db.jobs_by_user(&alex.id, 0, 10).await.unwrap();
        assert!(jobs.iter().any(|j| j.status == "done"));
        let failed = db
            .jobs_by_user(&db.user_by_name("jordan").await.unwrap().0.id, 0, 10)
            .await
            .unwrap();
        assert!(failed.iter().any(|j| j.status == "failed"));
        assert_eq!(db.notifications_unread(&alex.id).await.unwrap(), 2);

        let before = db.user_ids_all().await.unwrap().len();
        assert!(matches!(
            ensure_seeded(&db, &media).await.unwrap(),
            Seed::Present
        ));
        assert_eq!(db.user_ids_all().await.unwrap().len(), before);
        assert_eq!(before, 8);
    }
}
