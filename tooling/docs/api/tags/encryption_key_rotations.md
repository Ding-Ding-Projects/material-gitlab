---
name: Encryption key rotations
external_docs: https://docs.gitlab.com/api/admin/encryption_key_rotations/
---
Use this API to see how far GitLab is in re-encrypting data with a new encryption key.

This API is read-only. It reads the status GitLab keeps for each rotation, so it stays
available after the background operations that re-encrypt the data are removed.
