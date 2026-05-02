# VS Code Remote Development

This platform is designed to support VS Code Remote SSH.

## Developer Requirements

On the developer workstation:

- VS Code installed
- Remote - SSH extension installed
- SSH access to assigned dev host

## Remote Host Requirements

The remote dev host should have:

- OpenSSH server
- Git
- Build tools
- Project dependencies

## Future Direction

Access should eventually be managed via SSO or Tailscale rather than manually distributed SSH keys.