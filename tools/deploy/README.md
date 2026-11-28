# Deploy scripts

Entry points (run from the repo root):

| Command | What it does |
|---------|--------------|
| `npm run deploy:preview` | `build.sh` (production build + `.htaccess` check), then uploads `build/` to `test.1ink.us/image_video_effects-preview` (`deploy_app_only.py --target preview`). |
| `npm run deploy:app` | Uploads the production app bundle (`--target prod`). |
| `npm run sync:shaders` | Uploads shaders missing from the storage API (`sync_shaders_to_storage.py`). |
| `python3 tools/deploy/deploy_app_only.py --target preview --dry-run` | Prints the upload plan. Needs no credentials and writes nothing. |

## Credentials

Every upload needs SFTP credentials. `deploy_credentials.load_credentials()` reads them in this order, first match wins:

1. Environment variables.
2. `.env.deploy` in the repo root (gitignored). Copy `.env.deploy.example` and fill it in.
3. `~/.config/pixelocity/deploy.env`.
4. An SSH key: `DEPLOY_KEY` (or `FTP_KEY`), else `~/.ssh/id_ed25519` or `~/.ssh/id_rsa`.
5. An interactive password prompt, only when stdin is a TTY.

Accepted keys:

| Field | Keys |
|-------|------|
| Host | `DEPLOY_HOST`, `FTP_HOST` (default `1ink.us`) |
| Port | `DEPLOY_PORT`, `FTP_PORT` (default `22`) |
| User | `DEPLOY_USER`, `FTP_USER` (default `ford442`) |
| Password | `DEPLOY_PASS`, `FTP_PASS`, `SHADER_SYNC_PASSWORD` |
| Key | `DEPLOY_KEY`, `FTP_KEY` |

With none of these set and no TTY, the script exits with:

```
No deploy credentials found. ...
```

**`DEPLOY_TOKEN` is not read by any script in this directory.** Setting it has no effect on deploys. Use `DEPLOY_PASS` or `DEPLOY_KEY`.

## Tests

```bash
cd tools/deploy && python3 -m pytest -q test_deploy_credentials.py test_deploy_dry_run.py
```

These need `pytest` installed (the storage_manager requirements include it).
