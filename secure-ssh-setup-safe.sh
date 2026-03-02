#!/bin/bash

set -e

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 user@host /path/to/public_key.pub"
    exit 1
fi

REMOTE="$1"
PUBKEY_PATH="$HOME/.ssh/$2.pub"

if [ ! -f "$PUBKEY_PATH" ]; then
    echo "Public key not found: $PUBKEY_PATH"
    exit 1
fi

BACKUP_FILE="/etc/ssh/sshd_config.bak.$(date +%F-%H%M%S)"

echo "=============================="
echo "Step 1: Upload public key"
echo "=============================="

cat "$PUBKEY_PATH" | ssh "$REMOTE" "
    set -e
    mkdir -p ~/.ssh
    chmod 700 ~/.ssh
    touch ~/.ssh/authorized_keys
    chmod 600 ~/.ssh/authorized_keys
    cat >> ~/.ssh/authorized_keys
"

echo "Public key uploaded."

echo "=============================="
echo "Step 2: Backup sshd_config"
echo "=============================="

ssh "$REMOTE" "sudo cp /etc/ssh/sshd_config $BACKUP_FILE"

echo "Backup created at $BACKUP_FILE"

echo "=============================="
echo "Step 3: Enable Pubkey only (keep password for now)"
echo "=============================="

ssh "$REMOTE" "
    sudo sed -i 's/^#*PubkeyAuthentication.*/PubkeyAuthentication yes/' /etc/ssh/sshd_config
"

ssh "$REMOTE" "sudo sshd -t"
ssh "$REMOTE" "sudo systemctl restart ssh || sudo systemctl restart sshd"

echo "=============================="
echo "Step 4: Test key login"
echo "=============================="

if ssh -o BatchMode=yes -o ConnectTimeout=5 "$REMOTE" "echo KEY_OK" 2>/dev/null | grep -q KEY_OK; then
    echo "✅ SSH key login verified."
else
    echo "❌ SSH key login failed. Aborting."
    exit 1
fi

echo "=============================="
echo "Step 5: Disable password & root login"
echo "=============================="

ssh "$REMOTE" "
    sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
    sed -i 's/^#*ChallengeResponseAuthentication.*/ChallengeResponseAuthentication no/' /etc/ssh/sshd_config
    sed -i 's/^#*PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config
"

if ssh "$REMOTE" "sudo sshd -t"; then
    echo "Config syntax OK"
else
    echo "Config invalid. Rolling back..."
    ssh "$REMOTE" "sudo cp $BACKUP_FILE /etc/ssh/sshd_config"
    ssh "$REMOTE" "sudo systemctl restart ssh || sudo systemctl restart sshd"
    exit 1
fi

ssh "$REMOTE" "sudo systemctl restart ssh || sudo systemctl restart sshd"

echo "=============================="
echo "🎉 SSH Hardened Successfully!"
echo "=============================="
echo "✔ Password login disabled"
echo "✔ Root login disabled"
echo "✔ Backup stored at: $BACKUP_FILE"