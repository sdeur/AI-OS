# Higgsfield prepaid API

## Connection state

- User confirms an API account, credentials and funded balance.
- Local credentials configured. A live authenticated price-estimation request succeeded, returning USD 0.004. No generation was submitted. This estimate is a point-in-time result, not a current price guarantee or balance check.
- The Higgsfield plugin was disconnected. Use this helper for prepaid API work.

## One-time Windows setup

Run in PowerShell from this repository:

```powershell
powershell.exe -NoProfile -File .\scripts\higgsfield-api.ps1 -Action Configure
```

Enter the API key ID and secret at the prompts, never in chat or shell command arguments. The secret input is hidden. Credentials are saved in `.local/higgsfield.credentials.xml`, excluded from Git. Windows encrypts the secret for the current Windows user on this computer. This does not protect it from other processes running as that user.

Check local loading without spending funds or contacting Higgsfield:

```powershell
powershell.exe -NoProfile -File .\scripts\higgsfield-api.ps1 -Action Check
```

## API requests

Verify live API access without submitting a generation:

```powershell
powershell.exe -NoProfile -File .\scripts\higgsfield-api.ps1 -Action Verify
```

This calls only the official `/estimate/higgsfield-ai/soul/v2/standard` endpoint with a generic prompt and prints the estimate. It does not call a generation endpoint. Credential decryption must run under the Windows account and protection context that saved the secret; Codex's sandbox could not decrypt it, while an approved execution outside the sandbox succeeded.

- Base URL: `https://api.higgsfield.ai`.
- Authentication: `Authorization: Key KEY_ID:KEY_SECRET`.
- Discover a model in the API console, then read that model's current documentation for its endpoint, JSON schema, price and environment. Never substitute a plugin model ID.
- Quote the specific generation settings and get spending approval before submission. The helper's flag is a manual guard, not a price estimator or budget enforcement system.
- Put the approved JSON request in a local file. Submit using its documented relative endpoint:

```powershell
pwsh -File .\scripts\higgsfield-api.ps1 -Action Submit -ModelPath 'DOCUMENTED/MODEL/ENDPOINT' -PayloadFile '.local/request.json' -ApproveSpend
```

The endpoint above is a placeholder. Use the exact endpoint from the model documentation. Record the returned request ID. Check it using:

```powershell
pwsh -File .\scripts\higgsfield-api.ps1 -Action Status -RequestId 'RETURNED_REQUEST_ID'
```

The helper makes no automatic retries. A lost submission response may mean a paid job exists. Check the API console before resubmitting. Never print or log the authorization header or credential file.

## Automatic image saving

- User preference: save every Higgsfield image locally without a separate request.
- Submit waits up to five minutes for completion, then saves all returned images to `assets/higgsfield/<request-id>/<description>-01.png` (or the returned file extension). The JSON result includes `local_images` with absolute paths.
- Pass `-ImageName 'golden-retriever-puppy-on-grass'` when submitting to get filenames such as `golden-retriever-puppy-on-grass-01.png`. Choose a short subject and scene description without sensitive information. If omitted, the first ten prompt words are used, or the model name if no prompt exists.
- Names are sanitized and limited to 80 characters before numbering and extension. Receipts preserve the chosen title for later Status calls. A `.image-name.txt` file in the output folder keeps repeat saves consistent. Existing images retain their prior names.
- Status also saves completed images automatically. Existing nonempty files are reused. Downloads use temporary files so an interrupted download is retried on the next Status call.
- If waiting times out or downloading fails, resume with Status for the same request ID. Do not submit a duplicate paid generation. Accepted job receipts are saved under ignored `.local/higgsfield-requests/`.
- Saving happens while this helper is running. Jobs that outlast its wait need a later Status call. Agents must follow the job through completion and supply local file links.
- API authorization headers are never sent to image download hosts.

## Official references

- [API console](https://open.higgsfield.ai/)
- [Authentication](https://docs.higgsfield.ai/docs/authentication)
- [Documentation index and model discovery](https://docs.higgsfield.ai/docs/llms.txt)
- [API billing versus plugin billing](https://higgsfield.ai/creator-hub/help-center/integrations/what-is-the-higgsfield-api)
