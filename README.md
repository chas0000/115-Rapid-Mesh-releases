# 115 Rapid Mesh Releases

Public release artifacts, signed update manifest and one-click installer for [115 Rapid Mesh](https://github.com/chas0000/115-Rapid-Mesh).

- `manifest.json` + `manifest.json.sig`: Ed25519-signed update manifest consumed by the app (`update.source_url`).
- `rapid-mesh_<version>_linux_{amd64,arm64}.tar.gz`: static binaries + `install.sh` + `config.example.yaml`.
- `install.sh`: one-click systemd installer (`curl -fsSL https://github.com/chas0000/115-Rapid-Mesh-releases/releases/latest/download/install.sh | sudo bash`).

The signing private key is never stored in this repository.
