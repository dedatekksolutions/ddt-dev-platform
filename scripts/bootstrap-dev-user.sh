#!/usr/bin/env bash
set -euo pipefail

USERNAME=""
FULLNAME=""
EMAIL=""
SSH_KEY=""
ENABLE_SUDO="no"

usage() {
  cat <<EOF
Usage:
  sudo ./scripts/bootstrap-dev-user.sh \\
    --user firstname-lastname \\
    --name "Full Name" \\
    --email "user@example.com" \\
    --ssh-key "ssh-ed25519 AAAA..." \\
    --sudo yes|no
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) USERNAME="$2"; shift 2 ;;
    --name) FULLNAME="$2"; shift 2 ;;
    --email) EMAIL="$2"; shift 2 ;;
    --ssh-key) SSH_KEY="$2"; shift 2 ;;
    --sudo) ENABLE_SUDO="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

[[ "$(id -u)" -eq 0 ]] || { echo "Run with sudo/root" >&2; exit 1; }

[[ -n "$USERNAME" ]] || { echo "--user required" >&2; exit 1; }
[[ -n "$FULLNAME" ]] || { echo "--name required" >&2; exit 1; }
[[ -n "$EMAIL" ]] || { echo "--email required" >&2; exit 1; }
[[ -n "$SSH_KEY" ]] || { echo "--ssh-key required" >&2; exit 1; }

if ! [[ "$USERNAME" =~ ^[a-z][a-z0-9_-]{2,31}$ ]]; then
  echo "Invalid username: $USERNAME" >&2
  echo "Use format: firstname-lastname" >&2
  exit 1
fi

if ! [[ "$ENABLE_SUDO" =~ ^(yes|no)$ ]]; then
  echo "--sudo must be yes or no" >&2
  exit 1
fi

apt-get update
apt-get install -y git curl ca-certificates openssh-client build-essential vim

if id "$USERNAME" >/dev/null 2>&1; then
  echo "User already exists: $USERNAME"
else
  useradd --create-home --shell /bin/bash --comment "$FULLNAME" "$USERNAME"
  echo "Created user: $USERNAME"
fi

HOME_DIR="$(getent passwd "$USERNAME" | cut -d: -f6)"
SSH_DIR="$HOME_DIR/.ssh"
AUTH_KEYS="$SSH_DIR/authorized_keys"

install -d -m 0700 -o "$USERNAME" -g "$USERNAME" "$SSH_DIR"
touch "$AUTH_KEYS"
chown "$USERNAME:$USERNAME" "$AUTH_KEYS"
chmod 0600 "$AUTH_KEYS"

if ! grep -Fxq "$SSH_KEY" "$AUTH_KEYS"; then
  echo "$SSH_KEY" >> "$AUTH_KEYS"
  echo "Added SSH public key"
fi

if [[ "$ENABLE_SUDO" == "yes" ]]; then
  usermod -aG sudo "$USERNAME"
  echo "Added $USERNAME to sudo group"
fi

cat > "$HOME_DIR/.gitconfig" <<EOF
[user]
    name = $FULLNAME
    email = $EMAIL

[init]
    defaultBranch = main

[core]
    editor = vi

[pull]
    rebase = false
EOF

chown "$USERNAME:$USERNAME" "$HOME_DIR/.gitconfig"
chmod 0644 "$HOME_DIR/.gitconfig"

echo "Bootstrap complete for $USERNAME"