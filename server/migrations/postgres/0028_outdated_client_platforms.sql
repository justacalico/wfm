INSERT INTO wfm_settings(k,v)
SELECT 'allow_outdated_web_clients', v FROM wfm_settings WHERE k='allow_outdated_clients'
ON CONFLICT(k) DO NOTHING;
INSERT INTO wfm_settings(k,v)
SELECT 'allow_outdated_desktop_clients', v FROM wfm_settings WHERE k='allow_outdated_clients'
ON CONFLICT(k) DO NOTHING;
INSERT INTO wfm_settings(k,v)
SELECT 'allow_outdated_mobile_clients', v FROM wfm_settings WHERE k='allow_outdated_clients'
ON CONFLICT(k) DO NOTHING;
