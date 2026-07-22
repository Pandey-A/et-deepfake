# ElevateTrust (ET-DeepFake)

AI-assisted deepfake detection platform — Next.js frontend, Node.js API, Python analysis orchestrator.

## Local development

```bash
docker compose up -d
```

| Service | URL |
|---|---|
| Frontend | http://localhost:3000 |
| API | http://localhost:5001/api |
| Local email catcher (dev) | http://localhost:8025 |

Copy `server/.env.example` to `server/.env` for local SMTP settings.

## Production deployment

See **[DEPLOYMENT.md](./DEPLOYMENT.md)** for the full AWS EC2 + Docker + HTTPS guide for **elevatetrust.in**.

## Project structure

- `client_new/` — Next.js frontend
- `server/` — Express API (auth, uploads, admin)
- `deepfake_backend/` — Python URL analysis orchestrator
- `nginx/` — Reverse proxy configs for production
- `scripts/` — Deploy and SSL helper scripts

## Planning

- [Backend Planning](BACKEND_PLANNING.md)
