
#!/bin/bash
set -euo pipefail

# CampusConnect configuration
AWS_REGION="ap-south-1"
RDS_ENDPOINT="campusconnect-db-136.c3mc44woqld6.ap-south-1.rds.amazonaws.com"
EFS_ID="fs-07309bc5378d34c7"
GITHUB_USERNAME="varunkaushik2302"
ROLL_NO="136"

DB_NAME="studentdb"
DB_USER="admin"
APP_DIR="/opt/campusconnect"
PARAMETER_NAME="/campusconnect/136/db-password"

# Install required packages, including AWS CLI v2
dnf update -y
dnf install -y python3 python3-pip git nfs-utils awscli-2

# Retrieve database password securely
DB_PASSWORD="$(aws ssm get-parameter \
    --name "$PARAMETER_NAME" \
    --with-decryption \
    --query "Parameter.Value" \
    --output text \
    --region "$AWS_REGION")"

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

# Create isolated Python environment
python3 -m venv "$APP_DIR/venv"

"$APP_DIR/venv/bin/pip" install --upgrade pip
"$APP_DIR/venv/bin/pip" install -r requirements.txt
"$APP_DIR/venv/bin/pip" install gunicorn==23.0.0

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
ExecStart=/opt/campusconnect/venv/bin/gunicorn --workers 2 --bind 0.0.0.0:80 app:app
Restart=always

[Install]
WantedBy=multi-user.target
EOF

# Start application
systemctl daemon-reload
systemctl enable campusconnect
systemctl start campusconnect
