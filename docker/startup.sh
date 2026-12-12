#!/bin/sh
set -eu

# Container startup hook: keep the image's web root available, then run Nginx
# in the foreground so the container runtime can track its lifecycle.
test -s /usr/share/nginx/html/index.html
exec nginx -g 'daemon off;'
