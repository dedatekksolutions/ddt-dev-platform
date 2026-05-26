#!/usr/bin/env bash
set -euo pipefail

echo "DDT Dev Platform Bootstrap"
echo "--------------------------"

USERNAME=""
FULLNAME=""
EMAIL=""
SSH_KEY=""
ENABLE_SUDO="no"

usage() {
  cat <<EOF
Usage:
  sudo ./bootstrap-dev-user.sh \\
    --user firstname-lastname \\
    --name "Full Name" \\
    --email "user@example.com" \\
    --ssh-key "ssh-ed25519 AAAA..." \\
    --sudo yes|no
EOF
}

setup_ssh_agent_autoload() {
  local target_user="$1"
  local target_home="$2"
  local ssh_dir="$target_home/.ssh"
  local agent_script="$ssh_dir/agent-start.sh"
  local bashrc="$target_home/.bashrc"

  echo "Configuring SSH agent autoload..."

  cat > "$agent_script" <<'EOF'
#!/bin/bash

ENV="$HOME/.ssh/agent_env"

start_agent() {
    echo "Starting new SSH agent..."
    ssh-agent -s > "$ENV"
    chmod 600 "$ENV"
    source "$ENV" > /dev/null

    if [ -f "$HOME/.ssh/id_ed25519" ]; then
        ssh-add "$HOME/.ssh/id_ed25519"
    fi
}

if [ -f "$ENV" ]; then
    source "$ENV" > /dev/null
fi

ssh-add -l > /dev/null 2>&1
if [ $? -ne 0 ]; then
    start_agent
fi
EOF

  chown "$target_user:$target_user" "$agent_script"
  chmod 0700 "$agent_script"

  if ! grep -q "DDT SSH agent autoload" "$bashrc"; then
    cat >> "$bashrc" <<'EOF'

# DDT SSH agent autoload
if [ -f "$HOME/.ssh/agent-start.sh" ]; then
    source "$HOME/.ssh/agent-start.sh"
fi
EOF
    echo "Added SSH agent autoload to .bashrc"
  else
    echo "SSH agent autoload already present in .bashrc"
  fi

  chown "$target_user:$target_user" "$bashrc"
}

# ---------- Parse args ----------
if [[ $# -eq 0 ]]; then
  echo "No arguments supplied."
  usage
  exit 1
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) USERNAME="$2"; shift 2 ;;
    --name) FULLNAME="$2"; shift 2 ;;
    --email) EMAIL="$2"; shift 2 ;;
    --ssh-key) SSH_KEY="$2"; shift 2 ;;
    --sudo) ENABLE_SUDO="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1"; usage; exit 1 ;;
  esac
done

# ---------- Safety checks ----------
[[ "$(id -u)" -eq 0 ]] || { echo "Run with sudo/root"; exit 1; }

[[ -n "$USERNAME" ]] || { echo "--user required"; exit 1; }
[[ -n "$FULLNAME" ]] || { echo "--name required"; exit 1; }
[[ -n "$EMAIL" ]] || { echo "--email required"; exit 1; }
[[ -n "$SSH_KEY" ]] || { echo "--ssh-key required"; exit 1; }

if ! [[ "$USERNAME" =~ ^[a-z][a-z0-9_-]{2,31}$ ]]; then
  echo "Invalid username: $USERNAME"
  echo "Use format: firstname-lastname"
  exit 1
fi

if ! [[ "$ENABLE_SUDO" =~ ^(yes|no)$ ]]; then
  echo "--sudo must be yes or no"
  exit 1
fi

# ---------- Install base packages ----------
echo "Installing base packages..."
apt-get update
apt-get install -y git curl ca-certificates openssh-client openssh-server build-essential vim

# ---------- Create user ----------
if id "$USERNAME" >/dev/null 2>&1; then
  echo "User already exists: $USERNAME"
else
  useradd --create-home --shell /bin/bash --comment "$FULLNAME" "$USERNAME"
  echo "Created user: $USERNAME"
fi

HOME_DIR="$(getent passwd "$USERNAME" | cut -d: -f6)"
SSH_DIR="$HOME_DIR/.ssh"
AUTH_KEYS="$SSH_DIR/authorized_keys"

# ---------- Setup SSH ----------
echo "Configuring SSH access..."

install -d -m 0700 -o "$USERNAME" -g "$USERNAME" "$SSH_DIR"

touch "$AUTH_KEYS"
chown "$USERNAME:$USERNAME" "$AUTH_KEYS"
chmod 0600 "$AUTH_KEYS"

if ! grep -Fxq "$SSH_KEY" "$AUTH_KEYS"; then
  echo "$SSH_KEY" >> "$AUTH_KEYS"
  echo "Added SSH public key"
else
  echo "SSH key already present"
fi

# ---------- SSH agent autoload ----------
setup_ssh_agent_autoload "$USERNAME" "$HOME_DIR"

# ---------- Sudo ----------
if [[ "$ENABLE_SUDO" == "yes" ]]; then
  usermod -aG sudo "$USERNAME"
  echo "Added $USERNAME to sudo group"
fi

# ---------- Git config ----------
echo "Configuring Git..."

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

# ---------- Done ----------
echo ""
echo "Bootstrap complete for $USERNAME"
echo ""
echo "Next steps:"
echo "  su - $USERNAME"
echo "  ssh-add -l"
echo "  ssh -T git@github.com"