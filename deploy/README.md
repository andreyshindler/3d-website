# Self-hosting on a VPS

The app runs in a Docker container on `127.0.0.1:3010`, behind the nginx that is
already on the server. The database and product images stay in Supabase.

Before you start: a DNS `A` record for the site's domain must point at the server,
and ports 80 and 443 must be open.

```bash
git clone https://github.com/andreyshindler/3d-website.git /opt/kedem-3d-print
cd /opt/kedem-3d-print
cp deploy/env.production.example .env.production
nano .env.production          # fill in the values

deploy/deploy.sh app          # build and start the container
deploy/deploy.sh web          # nginx site + HTTPS certificate
deploy/deploy.sh telegram     # move the bot here, once the site works
```

- **Port 3010 taken?** Prefix every command: `APP_PORT=3020 deploy/deploy.sh app`.
- **Update:** `git pull && deploy/deploy.sh app`
- **Logs:** `docker compose logs -f web`
- **Database migrations** are not run by the script. When a release adds one, run
  `npx prisma migrate deploy` with `DIRECT_URL` set.
- **Going back to Vercel:** both deployments use the same database, so the Vercel
  site keeps working. Only the bot has to be moved back, with Telegram's `setWebhook`.
