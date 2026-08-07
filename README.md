# Nginx Load Balancer + SSL localhost + Backend

A Docker-based Nginx load balancer that distributes traffic across **3 Laravel 13 backend instances** using weighted round-robin. The whole stack — Nginx + 3x Laravel — runs with a single `docker compose up -d`.

Nginx (Reverse Proxy 80 -> 9000 port) → backend / backend2 / backend3

## 📋 Overview

- **Nginx** acts as a reverse proxy / load balancer (port 80 / 443)
- **3 Laravel 13 instances** run as backends on PHP-FPM (port 9000, internal)
- **Weighted load balancing**: backend (weight=3), backend2 (weight=2), backend3 (weight=1)
- The only route is `GET /` which returns `{"runN": true}` where N identifies the backend instance
- Each backend returns a unique response so you can verify which instance handled the request

## 🏗️ Project Structure

```
nginx-loadbalancer/
├── backend/              # Laravel 13 project (shared by all 3 instances)
│   ├── app/
│   ├── routes/web.php    # Route: GET / -> {"runN": true} based on BACKEND_ID
│   ├── config/app.php    # Includes backend_id config
│   ├── public/           # Laravel public dir (document root for Nginx)
│   ├── Dockerfile        # PHP 8.3-FPM Alpine image
│   ├── entrypoint.sh     # Auto-creates .env, sets BACKEND_ID, fixes permissions
│   ├── .env.example      # Default env with file-based session/cache
│   ├── .dockerignore
│   └── ...
├── conf.d/
│   └── app.conf          # Nginx config with 3 upstream servers
├── logs/                 # Nginx access & error logs
├── ssl/                  # SSL certificates (optional)
├── docker-compose.yml    # Nginx + 3 backend services
└── nginx.conf            # Main Nginx config
```

## 🚀 Features

- **Weighted Load Balancing**: Nginx distributes traffic across 3 Laravel instances (ratio 3:2:1)
- **Reverse Proxy**: Nginx forwards PHP requests to Laravel via `fastcgi_pass`
- **Laravel 13 Backend**: PHP 8.3-FPM, single JSON endpoint per instance
- **Auto .env Setup**: `entrypoint.sh` creates `.env` from `.env.example` and generates `APP_KEY` if missing
- **Per-Instance Identification**: Each backend returns `{"runN": true}` based on `BACKEND_ID`
- **Failover Protection**: `max_fails=3 fail_timeout=30s` — if a backend fails 3 times, Nginx skips it for 30s
- **SSL Support**: Built-in `ssl/` directory for HTTPS (disabled by default)
- **Centralized Logging**: Nginx logs in `logs/` directory
- **Docker-based**: One command to build and run everything

## 📦 Prerequisites

- Docker (version 20.10 or higher)
- Docker Compose (v2 or `docker compose` plugin)

## 🔧 Quick Start

1. **Clone the repository**
   ```bash
   git clone https://github.com/roshandelpoor/nginx-forwarder.git
   cd nginx-forwarder
   ```

2. **Build and start all services**
   ```bash
   docker compose up -d --build
   ```

   This will:
   - Build the Laravel PHP-FPM image from `backend/Dockerfile`
   - Start the `nginx-proxy` container (Nginx) on ports 80 & 443
   - Start 3 Laravel backend containers (`laravel-backend-1`, `laravel-backend-2`, `laravel-backend-3`) on port 9000 (internal)
   - Connect all 4 containers on the `app-network` bridge network

3. **Test the load balancer**
   ```bash
   curl http://localhost/
   ```
   Each request may be handled by a different backend. Run it multiple times:
   ```bash
   for i in $(seq 1 12); do curl -s http://localhost/; echo ""; done
   ```
   Sample output:
   ```json
   {"run1":true}
   {"run2":true}
   {"run1":true}
   {"run3":true}
   {"run2":true}
   {"run1":true}
   {"run1":true}
   {"run2":true}
   {"run1":true}
   {"run3":true}
   {"run2":true}
   {"run1":true}
   ```
   The distribution follows the weight ratio **3:2:1** — `run1` appears ~6 times, `run2` ~4 times, `run3` ~2 times out of 12 requests.

4. **Check Nginx health**
   ```bash
   curl http://localhost/nginx-health
   ```
   Expected response:
   ```
   healthy
   ```

## 🎯 Usage

### Starting the Service

```bash
docker compose up -d --build
```

### Stopping the Service

```bash
docker compose down
```

### Viewing Logs

```bash
# All services
docker compose logs -f

# Nginx only
docker compose logs -f nginx

# Laravel backends only
docker compose logs -f backend backend2 backend3

# Nginx access/error log files
tail -f logs/access.log
tail -f logs/error.log
```

### Reloading Nginx Configuration

After editing files in `conf.d/`:

```bash
docker compose exec nginx nginx -s reload
```

Or restart the Nginx container:

```bash
docker compose restart nginx
```

### Running Artisan Commands

You can run artisan commands on any backend instance:

```bash
docker compose exec backend php artisan <command>
docker compose exec backend2 php artisan <command>
docker compose exec backend3 php artisan <command>
```

Examples:
```bash
docker compose exec backend php artisan migrate
docker compose exec backend php artisan route:list
docker compose exec backend php artisan key:generate
```

## ⚙️ How It Works

### Nginx Load Balancer (`conf.d/app.conf`)

The `upstream` block defines 3 backend servers with weighted round-robin:

```nginx
upstream backend_servers {
    server backend:9000 weight=3 max_fails=3 fail_timeout=30s;
    server backend2:9000 weight=2 max_fails=3 fail_timeout=30s;
    server backend3:9000 weight=1 max_fails=3 fail_timeout=30s;
}
```

- **Weighted Round-Robin**: Traffic is distributed in a 3:2:1 ratio across the 3 backends
- **`max_fails=3`**: If a backend fails 3 consecutive times, Nginx marks it as unavailable
- **`fail_timeout=30s`**: A failed backend is skipped for 30 seconds before being retried
- **`root /var/www/html/public`**: Serves Laravel's `public/` directory directly for static files
- **`location /`**: Uses `try_files` to route non-existent paths to `index.php`
- **`location ~ \.php$`**: Passes PHP execution to `fastcgi_pass backend_servers`
- **`/nginx-health`**: Built-in health check endpoint

### Laravel Backend (`backend/`)

- **Dockerfile**: `php:8.3-fpm-alpine` with `pdo`, `pdo_mysql`, `gd`, `zip`, `mbstring` extensions
- **Route**: `GET /` returns `{"runN": true}` where N is the `BACKEND_ID` — no views, no frontend
- **Port**: PHP-FPM listens on 9000 (internal, not exposed to host)
- **`entrypoint.sh`**: Automatically creates `.env` from `.env.example`, generates `APP_KEY`, sets `BACKEND_ID` from the container environment, and fixes storage permissions
- **`.env.example`**: Pre-configured with `SESSION_DRIVER=file`, `CACHE_STORE=file`, `QUEUE_CONNECTION=sync` (no database required)

### Per-Instance Configuration

Each backend container receives a `BACKEND_ID` environment variable via `docker-compose.yml`:

```yaml
backend:
  environment:
    - BACKEND_ID=1
backend2:
  environment:
    - BACKEND_ID=2
backend3:
  environment:
    - BACKEND_ID=3
```

The `entrypoint.sh` writes this into `.env`, and `config/app.php` exposes it as `config('app.backend_id')`. The route uses this value to return a unique JSON response per instance.

### Docker Compose (`docker-compose.yml`)

```yaml
services:
  nginx:      # Reverse proxy + load balancer on ports 80/443
  backend:    # Laravel PHP-FPM instance 1 (weight=3)
  backend2:   # Laravel PHP-FPM instance 2 (weight=2)
  backend3:   # Laravel PHP-FPM instance 3 (weight=1)
```

All containers share the `backend/` directory mounted at `/var/www/html`, so Nginx can read `public/` files and pass `.php` requests to FPM. Each backend runs the same codebase but with a different `BACKEND_ID`.

## 🔍 Troubleshooting

### Test Nginx Configuration

```bash
docker compose exec nginx nginx -t
```

### Check Container Status

```bash
docker compose ps
```

### View Container Logs

```bash
docker compose logs nginx
docker compose logs backend backend2 backend3
```

### Common Issues

1. **Port Already in Use**: Ensure ports 80 and 443 are not used by other services
2. **Permission Denied**: Run `chmod -R 775 backend/storage backend/bootstrap/cache`
3. **Configuration Errors**: Use `docker compose exec nginx nginx -t` to validate
4. **Laravel 500 Error**: Check `docker compose logs backend` and ensure `.env` exists with `APP_KEY`

### Rebuilding After Code Changes

```bash
docker compose up -d --build backend backend2 backend3
```

## 🔒 SSL / HTTPS Configuration

This project supports **two SSL modes** automatically:

| Mode | When | Certificate | Browser Trust |
|---|---|---|---|
| **Development** | `DOMAIN` is empty | Self-signed (auto-generated) | ⚠️ Warning |
| **Production** | `DOMAIN` is set | Let's Encrypt (auto-generated & auto-renewed) | ✅ Trusted |

### How It Works

1. **`nginx-entrypoint.sh`**: 
   - If `DOMAIN` is **empty** → generates a self-signed certificate
   - If `DOMAIN` is **set** → requests a Let's Encrypt certificate on startup, and renews it automatically on each container restart

2. **`nginx.Dockerfile`**: Custom Nginx image with `openssl` and `certbot` installed

3. **`conf.d/app.conf`**:
   - Port 80 serves `/.well-known/acme-challenge/` for Let's Encrypt verification
   - Port 80 redirects all other traffic to HTTPS
   - Port 443 serves the Laravel backends with SSL/TLS

### Development Mode (Self-Signed)

No configuration needed. Just run:

```bash
docker compose up -d --build
```

Certificate files are auto-generated in `ssl/`:

```
ssl/
├── certificate.crt   # Self-signed SSL certificate
└── private.key       # Private key
```

Test:
```bash
curl -sk https://localhost/
```

> ⚠️ Browsers will show a "Not Secure" warning. This is normal for self-signed certificates.

### Production Mode (Let's Encrypt)

1. Create a `.env` file in the project root (copy from `.env.example`):

```bash
cp .env.example .env
```

2. Set your domain and email:

```env
DOMAIN=yourdomain.com
LETSENCRYPT_EMAIL=your@email.com
```

3. Make sure your domain's DNS points to your server's IP address.

4. Start the project:

```bash
docker compose up -d --build
```

The entrypoint will:
- Generate a temporary self-signed certificate (so Nginx can start)
- Start Nginx in the background
- Request a Let's Encrypt certificate via ACME webroot challenge
- Replace the self-signed certificate with the real one
- Reload Nginx with the valid certificate

5. Test:

```bash
curl -s https://yourdomain.com/
```

### Automatic Renewal

Let's Encrypt certificates are valid for **90 days**. The entrypoint script checks and renews the certificate on **every container restart**:

```bash
docker compose restart nginx
```

For automatic periodic renewal, add a cron job on the host:

```bash
# Every day at 3 AM, restart Nginx to trigger renewal check
0 3 * * * cd /path/to/project && docker compose restart nginx
```

### Let's Encrypt Data

Let's Encrypt certificates and account data are stored in a Docker named volume (`letsencrypt`) to persist across container restarts.

### Using Your Own Certificate

If you already have a certificate, simply place it in the `ssl/` directory:

```bash
cp /path/to/your/certificate.crt ssl/certificate.crt
cp /path/to/your/private.key ssl/private.key
```

Then restart Nginx:

```bash
docker compose restart nginx
```

> The entrypoint will not overwrite existing certificates if `DOMAIN` is not set.

### SSL Settings in `conf.d/app.conf`

```nginx
server {
    listen 443 ssl;
    http2 on;
    server_name _;

    ssl_certificate /etc/nginx/ssl/certificate.crt;
    ssl_certificate_key /etc/nginx/ssl/private.key;

    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;
    ...
}
```

- **TLS 1.2 & 1.3**: Only modern protocols are enabled
- **High ciphers**: Strong cipher suites are enforced
- **HTTP/2**: Enabled for better performance

## 📝 Logs

Nginx logs are stored in the `logs/` directory:

- `access.log`: HTTP access logs
- `error.log`: Error and diagnostic logs

## 🔒 Security Considerations

- Keep SSL certificates secure and never commit them to version control
- Use strong SSL/TLS configurations
- Regularly update Docker images
- Implement rate limiting and access controls as needed

## 🤝 Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## 📄 License

This project is open source and available under the [MIT License](LICENSE).

## 👤 Author

**Roshandelpoor Mohammad**

- GitHub: [@roshandelpoor](https://github.com/roshandelpoor)

## 📚 Additional Resources

- [Nginx Documentation](https://nginx.org/en/docs/)
- [Docker Documentation](https://docs.docker.com/)
- [Docker Compose Documentation](https://docs.docker.com/compose/)
- [Laravel Documentation](https://laravel.com/docs/)
- [Nginx Reverse Proxy Guide](https://docs.nginx.com/nginx/admin-guide/web-server/reverse-proxy/)