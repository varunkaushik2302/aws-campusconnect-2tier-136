
#!/bin/bash
set -euxo pipefail

# CampusConnect configuration
RDS_ENDPOINT="campusconnect-db-136.c3mc44woqld6.ap-south-1.rds.amazonaws.com"
DB_PASSWORD="REPLACE_AT_LAUNCH"
EFS_ID="fs-07309bc5378d34c7"
GITHUB_USERNAME="varunkaushik2302"
ROLL_NO="136"

DB_NAME="studentdb"
DB_USER="admin"
AWS_REGION="ap-south-1"
APP_DIR="/opt/campusconnect"

# Install required packages
dnf update -y
dnf install -y python3 python3-pip git nfs-utils

# Install Python dependencies
python3 -m pip install --upgrade pip
python3 -m pip install Flask==3.1.0 PyMySQL==1.1.1 gunicorn==23.0.0

# Mount EFS
mkdir -p /mnt/efs

mount -t nfs4 -o nfsvers=4.1 \
"${EFS_ID}.efs.${AWS_REGION}.amazonaws.com:/" /mnt/efs

grep -q '/mnt/efs' /etc/fstab || echo \
"${EFS_ID}.efs.${AWS_REGION}.amazonaws.com:/ /mnt/efs nfs4 defaults,_netdev,nfsvers=4.1 0 0" >> /etc/fstab

# Download application
git clone -b main \
"https://github.com/${GITHUB_USERNAME}/aws-campusconnect-2tier-${ROLL_NO}.git" \
"$APP_DIR"

cd "$APP_DIR/App"

# Install application requirements
python3 -m pip install -r requirements.txt

# Configure database
cat > /etc/campusconnect.env <<EOF
DB_HOST=${RDS_ENDPOINT}
DB_USER=${DB_USER}
DB_PASSWORD=${DB_PASSWORD}
DB_NAME=${DB_NAME}
EFS_MOUNT=/mnt/efs
EOF

chmod 600 /etc/campusconnect.env

# Create systemd service
cat > /etc/systemd/system/campusconnect.service <<'EOF'
[Unit]
Description=CampusConnect Flask Application
After=network.target

[Service]
User=root
WorkingDirectory=/opt/campusconnect/App
EnvironmentFile=/etc/campusconnect.env
ExecStart=/usr/local/bin/gunicorn --workers 2 --bind 0.0.0.0:80 app:app
Restart=always

[Install]
WantedBy=multi-user.target
EOF

# Start application
systemctl daemon-reload
systemctl enable campusconnect
systemctl start campusconnect

