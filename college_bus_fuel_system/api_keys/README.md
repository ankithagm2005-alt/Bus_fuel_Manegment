# API Keys, Endpoints & Deployment Configuration

All API configuration references, environment variable templates, proxy settings, and REST endpoint documentation for **GM University – Bus Fuel Management System** are organized in this folder.

## Files in `api_keys/`

| File | Purpose |
|---|---|
| `README.md` | Overview of API keys, secret storage, and hosted links |
| `API_KEYS_AND_ENDPOINTS.txt` | Plain-text summary ready to attach or share with faculty |
| `api_keys_config.json` | Structured JSON reference of URLs, env keys, client storage keys, and API routes |
| `render_env_template.env` | Environment variable template for Render + TiDB Cloud (`MYSQL_PASSWORD`, `JWT_SECRET_KEY`, `SECRET_KEY` masked) |
| `vercel_rewrite.json` | Vercel `/api/*` rewrite config pointing to Render (`https://bus-fuel-manegment.onrender.com`) |

## Security Note

- **External Third-Party API Keys**: None (`0` external paid APIs are used).
- **Live Credentials & Secrets**: Real local database passwords and JWT secrets live strictly in `../.env` (git-ignored) and in **Render → Environment Variables**, never inside this folder.
