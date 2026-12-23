# Local secrets

The repository root `.env` is the local place for future credentials when an integration requires dotenv settings. It is excluded from Git. `.env.example` contains only a commented template and may be shared. No actual credentials were added during setup.

## Adding credentials

1. Open `.env` locally in a text editor. Do not paste or attach its contents in chat.
2. Add descriptive entries such as `SERVICE_API_KEY=value`, with the actual value entered only in the local editor or a masked local setup prompt.
3. Configure the specific integration to load the required entries without printing them. Creating `.env` alone does not make scripts or connectors use it. Follow that integration's dotenv parser rules for quoting special characters.
4. Keep `.env.example` limited to variable names and blank values. Never copy populated `.env` contents into examples, documentation or logs.

Agents should check file existence or whether a required variable is present, not display file contents. A local program may read a required secret and send it only to the intended service for an authorized operation. Never place secrets in command arguments, URLs, or shell history.

## Existing Higgsfield connection

The working Higgsfield helper continues to use `.local/higgsfield.credentials.xml`, with its secret encrypted for the Windows account and computer. It does not load `.env`. There is no reason to create a duplicate plaintext Higgsfield secret to use this file.

## Protection limits

`.env` is plaintext, not encrypted storage. Git exclusions do not prevent forced commits, backups, sync, malware, or access by programs running under the same Windows account. Credentials used with an API are transmitted over HTTPS to that API for authentication. Do not promise that a dotenv file prevents every exposure.
