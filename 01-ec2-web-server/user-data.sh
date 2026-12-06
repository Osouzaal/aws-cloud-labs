#!/bin/bash
dnf install -y nginx
systemctl enable --now nginx
echo '<h1>Hello from my AWS lab</h1>' > /usr/share/nginx/html/index.html
