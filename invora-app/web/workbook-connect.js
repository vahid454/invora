/* Google tokens are ephemeral: no localStorage, Firebase writes or Invora API payloads. */
window.invoraConnectWorkbook = function (encoded) {
  const options = JSON.parse(encoded);
  return new Promise((resolve, reject) => {
    if (!window.google?.accounts?.oauth2) {
      reject(new Error('Google connection has not loaded. Check your connection and reopen setup.'));
      return;
    }
    const fail = message => reject(new Error(message));
    const client = google.accounts.oauth2.initTokenClient({
      client_id: options.clientId,
      scope: 'openid https://www.googleapis.com/auth/userinfo.email https://www.googleapis.com/auth/drive.file',
      include_granted_scopes: false,
      login_hint: options.ownerEmail,
      error_callback: () => fail('Google connection was cancelled or the popup was blocked. Your shop records are unchanged.'),
      callback: async response => {
        if (response.error || !response.access_token) { fail('Google did not grant workbook access. Retry when ready.'); return; }
        const token = response.access_token;
        const request = async (path, init = {}) => {
          const result = await fetch(`https://www.googleapis.com/drive/v3/${path}`, {
            ...init, cache: 'no-store', referrerPolicy: 'no-referrer',
            headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json', ...(init.headers || {}) },
          });
          if (!result.ok) throw new Error(result.status === 403 ? 'Google Drive access was refused. Check consent and available Drive storage, then retry.' : `Google Drive could not complete setup (${result.status}). Reopen setup to resume.`);
          return result.status === 204 ? {} : result.json();
        };
        try {
          const profile = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', { headers: { Authorization: `Bearer ${token}` }, cache: 'no-store', referrerPolicy: 'no-referrer' });
          if (!profile.ok) throw new Error('Google could not confirm the selected account.');
          const owner = await profile.json();
          if (!owner.email_verified || String(owner.email).toLowerCase() !== options.ownerEmail.toLowerCase()) throw new Error(`Select the Google account for ${options.ownerEmail}. No workbook was created.`);
          const q = `trashed = false and mimeType = 'application/vnd.google-apps.spreadsheet' and properties has { key='invoraProvisionId' and value='${options.provisionId}' }`;
          const found = await request(`files?${new URLSearchParams({ q, fields: 'files(id,name,owners(emailAddress),properties)', pageSize: '100' })}`);
          const matches = (found.files || []).filter(f => f.properties?.invoraShopId === options.shopId && f.owners?.some(o => o.emailAddress?.toLowerCase() === options.ownerEmail.toLowerCase()));
          if (matches.length > 1) throw new Error('More than one setup workbook was found. Contact Invora support; nothing has been overwritten.');
          const file = matches[0] || await request('files?fields=id,name', {
            method: 'POST', body: JSON.stringify({ name: options.workbookName, mimeType: 'application/vnd.google-apps.spreadsheet', properties: { invoraShopId: options.shopId, invoraProvisionId: options.provisionId } }),
          });
          const acl = await request(`files/${file.id}/permissions?fields=permissions(id,type,emailAddress,role)`);
          const existing = (acl.permissions || []).find(p => p.type === 'user' && p.emailAddress?.toLowerCase() === options.runtimeEmail.toLowerCase());
          if (!existing) await request(`files/${file.id}/permissions?sendNotificationEmail=false`, { method: 'POST', body: JSON.stringify({ type: 'user', role: 'writer', emailAddress: options.runtimeEmail }) });
          else if (!['writer', 'owner'].includes(existing.role)) await request(`files/${file.id}/permissions/${existing.id}`, { method: 'PATCH', body: JSON.stringify({ role: 'writer' }) });
          resolve(JSON.stringify({ spreadsheetId: file.id, requestId: options.requestId }));
        } catch (error) { fail(error.message || 'Workbook connection failed. Reopen setup to resume.'); }
      },
    });
    client.requestAccessToken({ prompt: 'select_account' });
  });
};
