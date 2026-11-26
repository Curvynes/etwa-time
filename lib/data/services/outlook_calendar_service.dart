import 'dart:convert';

import '../../core/core.dart';
import '../../domain/domain.dart';

/// Manages Microsoft Outlook Web authentication session discovery, calendar selection
/// (including personal, shared, people, and group calendars), and event extraction
/// for user-selected Outlook calendars only.
class OutlookCalendarService {
  OutlookCalendarService._();

  static const String webProfileName = 'bbc_outlook';
  static const String initialUrl = 'https://outlook.office.com/calendar/';
  static const String mobileUserAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static bool isOutlookCalendarHost(Uri? uri) {
    final host = uri?.host.toLowerCase() ?? '';
    return host.contains('outlook.office') ||
        host.contains('outlook.live') ||
        host.contains('outlook.cloud');
  }

  /// Idempotent CSP-safe hook capturing OWA calendar responses (personal, shared,
  /// and unified groups) during SPA hydration.
  static const String installPassiveObserverScript = r'''
(() => {
  try {
    if (window.__bbcOutlookObserverInstalled) return true;
    window.__bbcOutlookObserverInstalled = true;
    const cache = window.__bbcOutlookCache || { calendarResponses: [], eventResponses: {}, sessionData: [] };
    window.__bbcOutlookCache = cache;

    const recordUrlPayload = (url, data) => {
      try {
        const lower = String(url || '').toLowerCase();
        if (!data || typeof data !== 'object') return;
        if (lower.includes('sessiondata.ashx')) {
          cache.sessionData.push(data);
        } else if (
          lower.includes('getcalendarfolders') ||
          lower.includes('getuserunifiedgroups') ||
          lower.includes('calendargroups') ||
          lower.includes('/me/calendars') ||
          lower.includes('findfolder')
        ) {
          cache.calendarResponses.push(data);
        } else if (
          lower.includes('getcalendarview') ||
          lower.includes('finditem') ||
          lower.includes('calendarview')
        ) {
          const match = String(url).match(/calendars\/([^/?]+)/i);
          const key = match ? decodeURIComponent(match[1]) : 'default';
          if (!Array.isArray(cache.eventResponses[key])) cache.eventResponses[key] = [];
          cache.eventResponses[key].push(data);
        }
      } catch (_) {}
    };

    const matchesObserved = (url) => {
      const lower = String(url || '').toLowerCase();
      return lower.includes('sessiondata.ashx') ||
        lower.includes('getcalendarfolders') ||
        lower.includes('getuserunifiedgroups') ||
        lower.includes('calendargroups') ||
        lower.includes('/me/calendars') ||
        lower.includes('/users/') ||
        lower.includes('findfolder') ||
        lower.includes('getcalendarview') ||
        lower.includes('calendarview') ||
        lower.includes('finditem');
    };

    if (typeof window.fetch === 'function') {
      const origFetch = window.fetch.bind(window);
      window.fetch = async function(...args) {
        const res = await origFetch(...args);
        try {
          const reqUrl = (args[0] && args[0].url) ? args[0].url : String(args[0] || '');
          if (matchesObserved(reqUrl)) {
            res.clone().json().then((json) => recordUrlPayload(reqUrl, json)).catch(() => {});
          }
        } catch (_) {}
        return res;
      };
    }

    if (window.XMLHttpRequest && XMLHttpRequest.prototype) {
      const origOpen = XMLHttpRequest.prototype.open;
      const origSend = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.open = function(method, url, ...rest) {
        this.__bbcUrl = String(url || '');
        return origOpen.call(this, method, url, ...rest);
      };
      XMLHttpRequest.prototype.send = function(...args) {
        try {
          const reqUrl = String(this.__bbcUrl || '');
          if (matchesObserved(reqUrl)) {
            this.addEventListener('load', () => {
              try {
                if (this.status >= 200 && this.status < 300 && this.responseText) {
                  recordUrlPayload(reqUrl, JSON.parse(this.responseText));
                }
              } catch (_) {}
            });
          }
        } catch (_) {}
        return origSend.apply(this, args);
      };
    }
    return true;
  } catch (_) {
    return false;
  }
})();
''';

  static const String _sharedJsHelpers = r'''
const clean = (s) => (s || '').toString().replace(/\s+/g, ' ').trim();

const getCookie = (name) => {
  const target = name.toLowerCase();
  const parts = (document.cookie || '').split(';');
  for (const part of parts) {
    const idx = part.indexOf('=');
    if (idx < 0) continue;
    const k = part.slice(0, idx).trim();
    if (k.toLowerCase() === target) {
      try {
        return decodeURIComponent(part.slice(idx + 1).trim());
      } catch (_) {
        return part.slice(idx + 1).trim();
      }
    }
  }
  return '';
};

const extractEmailFromText = (txt) => {
  if (!txt) return null;
  const m = String(txt).match(/[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/);
  return m ? m[0] : null;
};

const getCanary = () => {
  return getCookie('X-OWA-CANARY') ||
    getCookie('X-OWA-CANARY-TOKEN') ||
    (window.owaCanary ? String(window.owaCanary) : '') ||
    '';
};

const findMsalContext = () => {
  let graphToken = null;
  let outlookToken = null;
  let accountEmail = null;
  const nowSec = Math.floor(Date.now() / 1000);
  const storages = [];
  try { if (window.sessionStorage) storages.push(window.sessionStorage); } catch (_) {}
  try { if (window.localStorage) storages.push(window.localStorage); } catch (_) {}

  for (const store of storages) {
    for (let i = 0; i < store.length; i++) {
      const key = store.key(i);
      if (!key) continue;
      const raw = store.getItem(key);
      if (!raw || raw.charAt(0) !== '{') continue;
      let parsed = null;
      try { parsed = JSON.parse(raw); } catch (_) { continue; }
      if (!parsed || typeof parsed !== 'object') continue;

      if (parsed.credentialType === 'AccessToken' && parsed.secret) {
        const exp = Number(parsed.expiresOn || parsed.extendedExpiresOn || 0);
        if (exp > 0 && exp < nowSec + 30) continue;
        const target = String(parsed.target || parsed.scopes || key || '').toLowerCase();
        if (target.includes('graph.microsoft.com')) {
          if (!graphToken || target.includes('calendar')) graphToken = String(parsed.secret);
        } else if (
          target.includes('outlook.office') ||
          target.includes('outlook.live') ||
          target.includes('outlook.cloud') ||
          target.includes('calendars.read') ||
          target.includes('substrate.office.com')
        ) {
          if (!outlookToken || target.includes('calendar')) outlookToken = String(parsed.secret);
        }
      }

      if (!accountEmail && (parsed.username || parsed.userPrincipalName || parsed.mail)) {
        const cand = extractEmailFromText(parsed.username || parsed.userPrincipalName || parsed.mail);
        if (cand) accountEmail = cand;
      }
      if (!accountEmail && parsed.owaUserConfig && parsed.owaUserConfig.SessionSettings) {
        const cand = extractEmailFromText(parsed.owaUserConfig.SessionSettings.UserEmailAddress);
        if (cand) accountEmail = cand;
      }
    }
  }
  return { graphToken, outlookToken, accountEmail };
};
''';

  /// Async JS body discovering BOTH personal AND shared / people / group Outlook
  /// calendars without stopping early when personal calendars are returned first.
  static const String extractUserAndCalendarsScript = '''
$_sharedJsHelpers

const msal = findMsalContext();
let accountEmail = msal.accountEmail || null;
const calendars = [];
const byId = new Map();
const seenOwnerName = new Map();
const diagnostics = [];

const normalizeOwner = (owner) => {
  const email = extractEmailFromText(owner);
  return email ? email.toLowerCase() : '';
};

const pushCal = (id, name, colorHex, opts = {}) => {
  const cleanName = clean(name);
  if (!cleanName) return;
  const owner = extractEmailFromText(opts.ownerEmail) || null;
  let cleanId = clean(id);
  if (!cleanId && owner) {
    cleanId = (opts.syntheticPrefix || 'shared:') + owner.toLowerCase();
  }
  if (!cleanId) return;

  const ownerKey = (normalizeOwner(owner || accountEmail || '') || clean(opts.groupName || '').toLowerCase()) + '|' + cleanName.toLowerCase();
  const existingById = byId.get(cleanId);
  if (existingById) {
    if (!existingById.ownerEmail && owner) existingById.ownerEmail = owner;
    if (!existingById.colorHex && colorHex) existingById.colorHex = clean(colorHex);
    if (!existingById.groupName && opts.groupName) existingById.groupName = clean(opts.groupName);
    if (opts.isShared) existingById.isShared = true;
    return;
  }

  const existingSameOwnerName = seenOwnerName.get(ownerKey);
  if (existingSameOwnerName) {
    if (!existingSameOwnerName.ownerEmail && owner) existingSameOwnerName.ownerEmail = owner;
    if (!existingSameOwnerName.colorHex && colorHex) existingSameOwnerName.colorHex = clean(colorHex);
    if (!existingSameOwnerName.groupName && opts.groupName) existingSameOwnerName.groupName = clean(opts.groupName);
    if (opts.isShared) existingSameOwnerName.isShared = true;
    return;
  }

  const entry = {
    id: cleanId,
    name: cleanName,
    colorHex: colorHex ? clean(colorHex) : null,
    ownerEmail: owner,
    groupName: opts.groupName ? clean(opts.groupName) : null,
    isShared: Boolean(opts.isShared)
  };
  byId.set(cleanId, entry);
  seenOwnerName.set(ownerKey, entry);
  calendars.push(entry);
};

const scanCalendarPayload = (obj, depth = 0, ctx = {}) => {
  if (!obj || typeof obj !== 'object' || depth > 9) return;
  if (Array.isArray(obj)) {
    for (const item of obj) scanCalendarPayload(item, depth + 1, ctx);
    return;
  }

  if (!accountEmail && (obj.UserEmailAddress || obj.EmailAddress || obj.Mail || obj.UserPrincipalName)) {
    const email = extractEmailFromText(obj.UserEmailAddress || obj.EmailAddress || obj.Mail || obj.UserPrincipalName);
    if (email) accountEmail = email;
  }

  const nextCtx = Object.assign({}, ctx);
  const groupTitle = obj.GroupName || obj.groupName || (obj.GroupType !== undefined ? (obj.Name || obj.DisplayName) : null);
  if (groupTitle && typeof groupTitle === 'string') {
    nextCtx.groupName = groupTitle;
    const gt = String(obj.GroupType || '').toLowerCase();
    const gl = groupTitle.toLowerCase();
    if (gt === 'peoplescalendars' || gt === 'othercalendars' || gt === 'sharedcalendars' ||
        gl.includes('shared') || gl.includes('freigeg') || gl.includes('andere') ||
        gl.includes('people') || gl.includes('personen') || gl.includes('team') || gl.includes('group')) {
      nextCtx.isSharedGroup = true;
    }
  }

  const ownerCandidate =
    (obj.MailboxOwner && (obj.MailboxOwner.EmailAddress || obj.MailboxOwner.Address || obj.MailboxOwner.SmtpAddress)) ||
    (obj.SharedCalendarOwner && (obj.SharedCalendarOwner.EmailAddress || obj.SharedCalendarOwner.Address)) ||
    (obj.Owner && (obj.Owner.Address || obj.Owner.address || obj.Owner.EmailAddress)) ||
    (obj.owner && (obj.owner.address || obj.owner.Address || obj.owner.email)) ||
    obj.OwnerEmailAddress ||
    obj.PrincipalSMTPAddress ||
    obj.GroupSmtpAddress ||
    obj.SmtpAddress ||
    null;

  const calId =
    (obj.FolderId && obj.FolderId.Id) ||
    (obj.SharedFolderId && obj.SharedFolderId.Id) ||
    obj.Id ||
    obj.id ||
    obj.CalendarId ||
    obj.folderId ||
    '';
  const calName = obj.CalendarName || obj.DisplayName || obj.Name || obj.name || '';
  const calColor = obj.HexColor || obj.hexColor || obj.CalendarColor || obj.Color || null;
  const ownerEmail = extractEmailFromText(ownerCandidate);
  const isDistinctOwner = Boolean(ownerEmail && accountEmail && ownerEmail.toLowerCase() !== accountEmail.toLowerCase());
  const looksLikeUnifiedGroup = Boolean((obj.GroupSmtpAddress || obj.SmtpAddress) && calName && obj.GroupClassId !== undefined);
  const looksLikeCalendar =
    obj.FolderId !== undefined ||
    obj.SharedFolderId !== undefined ||
    obj.CalendarName !== undefined ||
    obj.CanEdit !== undefined ||
    obj.canEdit !== undefined ||
    obj.IsDefaultCalendar !== undefined ||
    obj.isDefaultCalendar !== undefined ||
    obj.CanShare !== undefined ||
    obj.canShare !== undefined ||
    obj.OwnerEmailAddress !== undefined ||
    looksLikeUnifiedGroup ||
    (obj.__type && String(obj.__type).toLowerCase().includes('calendarfolder'));

  if (calName && looksLikeCalendar && (calId || ownerEmail)) {
    pushCal(
      calId,
      calName,
      typeof calColor === 'string' ? calColor : null,
      {
        ownerEmail,
        groupName: nextCtx.groupName,
        isShared: Boolean(nextCtx.isSharedGroup || isDistinctOwner || obj.IsLinkedIn || obj.SharedFolderId !== undefined),
        syntheticPrefix: looksLikeUnifiedGroup ? 'group:' : 'shared:'
      }
    );
  }

  for (const key of Object.keys(obj)) {
    const val = obj[key];
    if (!val || typeof val !== 'object') continue;
    if ((key === 'value' || key === 'Groups' || key === 'UnifiedGroups') && Array.isArray(val)) {
      for (const item of val) {
        if (!item || typeof item !== 'object') continue;
        const rOwner = extractEmailFromText(
          (item.Owner && (item.Owner.Address || item.Owner.address)) ||
          (item.owner && (item.owner.address || item.owner.Address)) ||
          item.SmtpAddress ||
          item.GroupSmtpAddress ||
          item.OwnerEmailAddress
        );
        const rId = (item.FolderId && item.FolderId.Id) || item.Id || item.id || '';
        const rName = item.Name || item.name || item.DisplayName || item.CalendarName || '';
        if (rName && (rId || rOwner)) {
          const rDistinct = Boolean(rOwner && accountEmail && rOwner.toLowerCase() !== accountEmail.toLowerCase());
          pushCal(
            rId,
            rName,
            item.HexColor || item.hexColor || item.CalendarColor || null,
            {
              ownerEmail: rOwner,
              groupName: nextCtx.groupName,
              isShared: Boolean(nextCtx.isSharedGroup || rDistinct || key === 'Groups' || key === 'UnifiedGroups'),
              syntheticPrefix: (key === 'Groups' || key === 'UnifiedGroups') ? 'group:' : 'shared:'
            }
          );
        }
      }
    }
    scanCalendarPayload(val, depth + 1, nextCtx);
  }
};

// 1. MSAL Microsoft Graph: personal calendars + ALL calendarGroups (shared/people/other)
if (msal.graphToken) {
  const gHeaders = {
    'Authorization': 'Bearer ' + msal.graphToken,
    'Accept': 'application/json'
  };
  try {
    if (!accountEmail) {
      const gMeRes = await fetch('https://graph.microsoft.com/v1.0/me', { headers: gHeaders });
      if (gMeRes.ok) {
        const me = await gMeRes.json();
        accountEmail = extractEmailFromText(me.mail || me.userPrincipalName) || accountEmail;
      }
    }
  } catch (_) {}

  try {
    const gCalRes = await fetch('https://graph.microsoft.com/v1.0/me/calendars?\$top=100', { headers: gHeaders });
    diagnostics.push('graph_cal:' + gCalRes.status);
    if (gCalRes.ok) {
      scanCalendarPayload(await gCalRes.json());
    }
  } catch (_) {
    diagnostics.push('graph_cal:err');
  }

  try {
    const grpRes = await fetch('https://graph.microsoft.com/v1.0/me/calendarGroups?\$top=50', { headers: gHeaders });
    diagnostics.push('graph_groups:' + grpRes.status);
    if (grpRes.ok) {
      const grpJson = await grpRes.json();
      const groups = Array.isArray(grpJson.value) ? grpJson.value : [];
      for (const grp of groups) {
        if (!grp || !grp.id) continue;
        try {
          const gcRes = await fetch(
            'https://graph.microsoft.com/v1.0/me/calendarGroups/' + encodeURIComponent(grp.id) + '/calendars?\$top=100',
            { headers: gHeaders }
          );
          if (gcRes.ok) {
            scanCalendarPayload(await gcRes.json(), 0, {
              groupName: grp.name || grp.Name || null,
              isSharedGroup: true
            });
          }
        } catch (_) {}
      }
    }
  } catch (_) {
    diagnostics.push('graph_groups:err');
  }
}

// 2. Outlook REST (/api/v2.0 and /api/beta) including /me/calendargroups & calendars per group
{
  const restHeaders = { 'Accept': 'application/json' };
  if (msal.outlookToken) restHeaders['Authorization'] = 'Bearer ' + msal.outlookToken;

  if (!accountEmail) {
    try {
      const meRes = await fetch('/api/v2.0/me', { credentials: 'include', headers: restHeaders });
      if (meRes.ok) scanCalendarPayload(await meRes.json());
    } catch (_) {}
  }

  for (const base of ['/api/v2.0', '/api/beta']) {
    try {
      const calRes = await fetch(base + '/me/calendars?\$top=100', { credentials: 'include', headers: restHeaders });
      diagnostics.push(base + '_cal:' + calRes.status);
      if (calRes.ok) scanCalendarPayload(await calRes.json());
    } catch (_) {
      diagnostics.push(base + '_cal:err');
    }

    try {
      const grpRes = await fetch(base + '/me/calendargroups?\$top=50', { credentials: 'include', headers: restHeaders });
      diagnostics.push(base + '_groups:' + grpRes.status);
      if (grpRes.ok) {
        const grpJson = await grpRes.json();
        const groups = Array.isArray(grpJson.value) ? grpJson.value : [];
        for (const grp of groups) {
          const gid = grp && (grp.Id || grp.id);
          if (!gid) continue;
          try {
            const gcRes = await fetch(
              base + '/me/calendargroups/' + encodeURIComponent(gid) + '/calendars?\$top=100',
              { credentials: 'include', headers: restHeaders }
            );
            if (gcRes.ok) {
              scanCalendarPayload(await gcRes.json(), 0, {
                groupName: grp.Name || grp.name || null,
                isSharedGroup: true
              });
            }
          } catch (_) {}
        }
      }
    } catch (_) {
      diagnostics.push(base + '_groups:err');
    }
  }
}

// 3. OWA sessiondata.ashx?app=Calendar (always run so shared/linked OWA groups merge)
try {
  const canary = getCanary();
  const sHeaders = {
    'Accept': 'application/json, text/plain, */*',
    'X-Req-Source': 'Calendar'
  };
  if (canary) sHeaders['X-OWA-CANARY'] = canary;
  const sRes = await fetch('/owa/sessiondata.ashx?app=Calendar', {
    method: 'POST',
    credentials: 'include',
    headers: sHeaders
  });
  diagnostics.push('sessiondata:' + sRes.status);
  const respCanary = sRes.headers ? (sRes.headers.get('X-OWA-CANARY') || sRes.headers.get('x-owa-canary')) : null;
  if (respCanary) window.owaCanary = respCanary;
  if (sRes.ok) {
    scanCalendarPayload(await sRes.json());
  }
} catch (_) {
  diagnostics.push('sessiondata:err');
}

// 4. OWA service.svc?action=GetCalendarFolders & GetUserUnifiedGroups (ALWAYS run)
{
  const canary = getCanary();
  const baseHeaders = {
    'Action': 'GetCalendarFolders',
    'Content-Type': 'application/json; charset=utf-8',
    'Accept': 'application/json',
    'X-Req-Source': 'Calendar'
  };
  if (canary) baseHeaders['X-OWA-CANARY'] = canary;

  const bodies = [
    {},
    {
      __type: 'GetCalendarFoldersJsonRequest:#Exchange',
      Header: {
        __type: 'JsonRequestHeaders:#Exchange',
        RequestServerVersion: 'Exchange2016'
      }
    }
  ];

  let gotFolders = false;
  for (let i = 0; i < bodies.length && !gotFolders; i++) {
    try {
      const encoded = JSON.stringify(bodies[i]);
      const owaHeaders = Object.assign({}, baseHeaders, {
        'X-OWA-UrlPostData': encodeURIComponent(encoded)
      });
      const owaRes = await fetch('/owa/service.svc?action=GetCalendarFolders&app=Calendar', {
        method: 'POST',
        credentials: 'include',
        headers: owaHeaders,
        body: encoded
      });
      diagnostics.push('getcal_' + i + ':' + owaRes.status);
      if (owaRes.ok) {
        const owaJson = await owaRes.json();
        scanCalendarPayload(owaJson);
        const groups = owaJson?.Body?.CalendarGroups || owaJson?.CalendarGroups || owaJson?.Body?.ResponseMessages?.Items?.[0]?.CalendarGroups;
        if (Array.isArray(groups) && groups.length > 0) gotFolders = true;
      }
    } catch (_) {
      diagnostics.push('getcal_' + i + ':err');
    }
  }

  // Microsoft 365 Unified Group calendars via OWA
  try {
    const grpPayload = JSON.stringify({
      __type: 'GetUserUnifiedGroupsJsonRequest:#Exchange',
      Header: {
        __type: 'JsonRequestHeaders:#Exchange',
        RequestServerVersion: 'Exchange2016'
      },
      Body: {
        __type: 'GetUserUnifiedGroupsRequest:#Exchange',
        RequestedGroupsSets: [{ FilterType: 'All', SortType: 'DisplayName', SortDirection: 'Ascending', GroupsLimit: 100 }]
      }
    });
    const uHeaders = {
      'Action': 'GetUserUnifiedGroups',
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      'X-Req-Source': 'Calendar',
      'X-OWA-UrlPostData': encodeURIComponent(grpPayload)
    };
    if (canary) uHeaders['X-OWA-CANARY'] = canary;
    const uRes = await fetch('/owa/service.svc?action=GetUserUnifiedGroups&app=Calendar', {
      method: 'POST',
      credentials: 'include',
      headers: uHeaders,
      body: grpPayload
    });
    diagnostics.push('unified_groups:' + uRes.status);
    if (uRes.ok) {
      scanCalendarPayload(await uRes.json(), 0, { groupName: 'Microsoft 365 Groups', isSharedGroup: true });
    }
  } catch (_) {
    diagnostics.push('unified_groups:err');
  }
}

// 5. Fallback FindFolder & Passive OWA cache & DOM fallback
if (calendars.length <= 3) {
  try {
    const canary = getCanary();
    const findBody = JSON.stringify({
      __type: 'FindFolderJsonRequest:#Exchange',
      Header: {
        __type: 'JsonRequestHeaders:#Exchange',
        RequestServerVersion: 'Exchange2016'
      },
      Body: {
        __type: 'FindFolderRequest:#Exchange',
        FolderShape: { __type: 'FolderResponseShape:#Exchange', BaseShape: 'AllProperties' },
        ParentFolderIds: [
          { __type: 'DistinguishedFolderId:#Exchange', Id: 'calendar' },
          { __type: 'DistinguishedFolderId:#Exchange', Id: 'root' }
        ],
        Traversal: 'Deep'
      }
    });
    const fHeaders = {
      'Action': 'FindFolder',
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      'X-Req-Source': 'Calendar',
      'X-OWA-UrlPostData': encodeURIComponent(findBody)
    };
    if (canary) fHeaders['X-OWA-CANARY'] = canary;
    const fRes = await fetch('/owa/service.svc?action=FindFolder&app=Calendar', {
      method: 'POST',
      credentials: 'include',
      headers: fHeaders,
      body: findBody
    });
    diagnostics.push('findfolder:' + fRes.status);
    if (fRes.ok) {
      const fJson = await fRes.json();
      const items = fJson?.Body?.ResponseMessages?.Items || [];
      for (const msg of items) {
        const folders = msg?.RootFolder?.Folders || [];
        for (const f of folders) {
          const fc = String(f?.FolderClass || '');
          const fid = f?.FolderId?.Id || f?.Id;
          const fname = f?.DisplayName || f?.Name;
          if (fid && fname && (!fc || fc.includes('IPF.Appointment'))) {
            pushCal(fid, fname, null);
          }
        }
      }
      scanCalendarPayload(fJson);
    }
  } catch (_) {
    diagnostics.push('findfolder:err');
  }
}

if (window.__bbcOutlookCache) {
  scanCalendarPayload(window.__bbcOutlookCache.calendarResponses);
  scanCalendarPayload(window.__bbcOutlookCache.sessionData);
}

if (!accountEmail) {
  const domAccountNodes = document.querySelectorAll('#mectrl_currentAccount_secondary, [data-tid="me-control-avatar"], button[aria-label*="@"]');
  for (const node of domAccountNodes) {
    const candidate = extractEmailFromText(node.textContent || node.getAttribute('aria-label') || '');
    if (candidate) {
      accountEmail = candidate;
      break;
    }
  }
}

{
  const nodes = document.querySelectorAll('[data-calid], [data-folder-id], [role="treeitem"][aria-label], [role="checkbox"][aria-label]');
  for (const node of nodes) {
    const id = node.getAttribute('data-calid') || node.getAttribute('data-folder-id') || '';
    const label = clean(node.getAttribute('aria-label') || node.textContent || '');
    if (id && label && label.length < 80) {
      pushCal(id, label, null);
    }
  }
}

return JSON.stringify({
  accountEmail: accountEmail || null,
  calendars,
  diagnostics
});
''';

  static String _formatWholeSecondUtcIso(DateTime utc) {
    final u = utc.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    String four(int v) => v.toString().padLeft(4, '0');
    return '${four(u.year)}-${two(u.month)}-${two(u.day)}T'
        '${two(u.hour)}:${two(u.minute)}:${two(u.second)}Z';
  }

  /// Builds an async JS body fetching calendar events ONLY for the user-checked [calendarIds],
  /// supporting personal, shared (`/users/{email}` & `X-AnchorMailbox`), and Microsoft 365 group calendars.
  static String buildFetchEventsScript(
    List<String> calendarIds,
    DateTime startUtc,
    DateTime endUtc, {
    Map<String, String> ownerEmailsByCalendarId = const {},
  }) {
    final idsJson = jsonEncode(calendarIds);
    final ownersJson = jsonEncode(ownerEmailsByCalendarId);
    final startIsoJson = jsonEncode(_formatWholeSecondUtcIso(startUtc));
    final endIsoJson = jsonEncode(_formatWholeSecondUtcIso(endUtc));

    return '''
$_sharedJsHelpers

const calendarIds = $idsJson;
const ownerEmailsByCalId = $ownersJson;
const startIso = $startIsoJson;
const endIso = $endIsoJson;
const eventsByCalendar = {};
const diagnostics = [];
const msal = findMsalContext();
const canary = getCanary();

const extractOwaEvents = (jsonObj) => {
  const out = [];
  const walk = (node, depth = 0) => {
    if (!node || typeof node !== 'object' || depth > 8) return;
    if (Array.isArray(node)) {
      for (const el of node) walk(el, depth + 1);
      return;
    }
    const subj = node.Subject || node.subject;
    const st = node.Start || node.start || node.StartWithTimeZone || node.StartTime;
    if (subj && st) {
      out.push(node);
      return;
    }
    for (const k of Object.keys(node)) {
      if (node[k] && typeof node[k] === 'object') walk(node[k], depth + 1);
    }
  };
  walk(jsonObj);
  return out;
};

for (const calId of calendarIds) {
  let collected = [];
  let fetched = false;
  const calDiag = [];
  const isSyntheticShared = calId.startsWith('shared:');
  const isSyntheticGroup = calId.startsWith('group:');
  const isSynthetic = isSyntheticShared || isSyntheticGroup;
  const rawOwner = ownerEmailsByCalId[calId] || (isSynthetic ? calId.slice(calId.indexOf(':') + 1) : null);
  const targetEmail = extractEmailFromText(rawOwner) || (isSynthetic ? calId.slice(calId.indexOf(':') + 1) : null);
  const signedInLower = (msal.accountEmail || '').toLowerCase();
  const isOtherMailbox = Boolean(targetEmail && targetEmail.toLowerCase() !== signedInLower);

  // 1. MSAL Microsoft Graph calendarView (personal, /users/{targetEmail}, or /groups/{id})
  if (msal.graphToken) {
    const graphUrls = [];
    if (!isSynthetic) {
      graphUrls.push(
        'https://graph.microsoft.com/v1.0/me/calendars/' + encodeURIComponent(calId) +
          '/calendarView?startDateTime=' + encodeURIComponent(startIso) +
          '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200'
      );
      if (!isOtherMailbox) {
        graphUrls.push(
          'https://graph.microsoft.com/v1.0/me/calendarView?startDateTime=' + encodeURIComponent(startIso) +
            '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200'
        );
      }
    }
    if (isSyntheticGroup && !targetEmail) {
      const grpKey = calId.slice(calId.indexOf(':') + 1);
      graphUrls.push(
        'https://graph.microsoft.com/v1.0/groups/' + encodeURIComponent(grpKey) +
          '/calendarView?startDateTime=' + encodeURIComponent(startIso) +
          '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200'
      );
    }
    if (targetEmail && (isOtherMailbox || isSynthetic)) {
      if (!isSynthetic) {
        graphUrls.push(
          'https://graph.microsoft.com/v1.0/users/' + encodeURIComponent(targetEmail) +
            '/calendars/' + encodeURIComponent(calId) +
            '/calendarView?startDateTime=' + encodeURIComponent(startIso) +
            '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200'
        );
      }
      graphUrls.push(
        'https://graph.microsoft.com/v1.0/users/' + encodeURIComponent(targetEmail) +
          '/calendar/calendarView?startDateTime=' + encodeURIComponent(startIso) +
          '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200'
      );
    }
    for (const url of graphUrls) {
      if (fetched) break;
      try {
        const res = await fetch(url, {
          headers: {
            'Authorization': 'Bearer ' + msal.graphToken,
            'Accept': 'application/json',
            'Prefer': 'outlook.timezone="UTC"'
          }
        });
        calDiag.push('graph:' + res.status);
        if (res.ok) {
          const data = await res.json();
          if (Array.isArray(data.value)) {
            collected = data.value;
            fetched = true;
          }
        }
      } catch (_) {
        calDiag.push('graph:err');
      }
    }
  }

  // 2. Outlook REST calendarview (/me or /users/{targetEmail} with X-AnchorMailbox)
  if (!fetched) {
    for (const base of ['/api/v2.0', '/api/beta']) {
      if (fetched) break;
      const restCandidates = [];
      if (!isSynthetic) {
        restCandidates.push({
          url: base + '/me/calendars/' + encodeURIComponent(calId) +
            '/calendarview?startDateTime=' + encodeURIComponent(startIso) +
            '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200',
          anchor: null
        });
        if (!isOtherMailbox) {
          restCandidates.push({
            url: base + '/me/calendarview?startDateTime=' + encodeURIComponent(startIso) +
              '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200',
            anchor: null
          });
        }
      }
      if (targetEmail && (isOtherMailbox || isSynthetic)) {
        if (!isSynthetic) {
          restCandidates.push({
            url: base + '/users/' + encodeURIComponent(targetEmail) +
              '/calendars/' + encodeURIComponent(calId) +
              '/calendarview?startDateTime=' + encodeURIComponent(startIso) +
              '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200',
            anchor: targetEmail
          });
        }
        restCandidates.push({
          url: base + '/users/' + encodeURIComponent(targetEmail) +
            '/calendarview?startDateTime=' + encodeURIComponent(startIso) +
            '&endDateTime=' + encodeURIComponent(endIso) + '&\$top=200',
          anchor: targetEmail
        });
      }
      for (const cand of restCandidates) {
        try {
          const headers = {
            'Accept': 'application/json',
            'Prefer': 'outlook.timezone="UTC"'
          };
          if (msal.outlookToken) headers['Authorization'] = 'Bearer ' + msal.outlookToken;
          if (cand.anchor) headers['X-AnchorMailbox'] = cand.anchor;
          const res = await fetch(cand.url, { credentials: 'include', headers });
          calDiag.push(base + ':' + res.status);
          if (res.ok) {
            const data = await res.json();
            if (Array.isArray(data.value)) {
              collected = data.value;
              fetched = true;
              break;
            }
          }
        } catch (_) {
          calDiag.push(base + ':err');
        }
      }
    }
  }

  // 3. OWA GetCalendarView (FolderId or DistinguishedFolderId with Mailbox, trying both anchor modes)
  const buildOwaTargets = () => {
    const targets = [];
    if (!isSynthetic) {
      targets.push({ ref: { __type: 'FolderId:#Exchange', Id: calId }, anchor: null, label: 'folder_noanchor' });
      if (targetEmail && isOtherMailbox) {
        targets.push({ ref: { __type: 'FolderId:#Exchange', Id: calId }, anchor: targetEmail, label: 'folder_anchor' });
      }
    }
    if (targetEmail) {
      targets.push({
        ref: {
          __type: 'DistinguishedFolderId:#Exchange',
          Id: 'calendar',
          Mailbox: { __type: 'EmailAddress:#Exchange', EmailAddress: targetEmail }
        },
        anchor: targetEmail,
        label: 'dist_anchor'
      });
      targets.push({
        ref: {
          __type: 'DistinguishedFolderId:#Exchange',
          Id: 'calendar',
          Mailbox: { __type: 'EmailAddress:#Exchange', EmailAddress: targetEmail }
        },
        anchor: null,
        label: 'dist_noanchor'
      });
    }
    return targets;
  };
  const owaTargets = buildOwaTargets();

  if (!fetched) {
    for (const target of owaTargets) {
      if (fetched) break;
      try {
        const bodyStr = JSON.stringify({
          __type: 'GetCalendarViewJsonRequest:#Exchange',
          Header: {
            __type: 'JsonRequestHeaders:#Exchange',
            RequestServerVersion: 'Exchange2016',
            TimeZoneContext: {
              __type: 'TimeZoneContext:#Exchange',
              TimeZoneDefinition: {
                __type: 'TimeZoneDefinitionType:#Exchange',
                Id: 'UTC'
              }
            }
          },
          Body: {
            __type: 'GetCalendarViewRequest:#Exchange',
            ParentFolderId: target.ref,
            StartDate: startIso,
            EndDate: endIso
          }
        });
        const headers = {
          'Action': 'GetCalendarView',
          'Content-Type': 'application/json; charset=utf-8',
          'Accept': 'application/json',
          'X-Req-Source': 'Calendar',
          'X-OWA-UrlPostData': encodeURIComponent(bodyStr)
        };
        if (canary) headers['X-OWA-CANARY'] = canary;
        if (target.anchor) headers['X-AnchorMailbox'] = target.anchor;
        const owaRes = await fetch('/owa/service.svc?action=GetCalendarView&app=Calendar', {
          method: 'POST',
          credentials: 'include',
          headers,
          body: bodyStr
        });
        calDiag.push('gcv_' + target.label + ':' + owaRes.status);
        if (owaRes.ok) {
          const jsonBody = await owaRes.json();
          const items = extractOwaEvents(jsonBody);
          const rm = jsonBody?.Body?.ResponseMessages?.Items?.[0];
          if (rm && rm.ResponseClass === 'Success') {
            collected = items;
            fetched = true;
          } else if (items.length > 0) {
            collected = items;
            fetched = true;
          } else if (rm && rm.ResponseCode) {
            calDiag.push('gcv_rc:' + rm.ResponseCode);
          }
        }
      } catch (_) {
        calDiag.push('gcv_' + target.label + ':err');
      }
    }
  }

  // 4. OWA FindItem
  if (!fetched || collected.length === 0) {
    for (const target of owaTargets) {
      if (collected.length > 0) break;
      try {
        const findStr = JSON.stringify({
          __type: 'FindItemJsonRequest:#Exchange',
          Header: {
            __type: 'JsonRequestHeaders:#Exchange',
            RequestServerVersion: 'Exchange2016',
            TimeZoneContext: {
              __type: 'TimeZoneContext:#Exchange',
              TimeZoneDefinition: {
                __type: 'TimeZoneDefinitionType:#Exchange',
                Id: 'UTC'
              }
            }
          },
          Body: {
            __type: 'FindItemRequest:#Exchange',
            ItemShape: {
              __type: 'ItemResponseShape:#Exchange',
              BaseShape: 'AllProperties'
            },
            ParentFolderIds: [target.ref],
            Traversal: 'Shallow',
            CalendarView: {
              __type: 'CalendarViewType:#Exchange',
              StartDate: startIso,
              EndDate: endIso,
              MaxEntriesReturned: 200
            }
          }
        });
        const headers = {
          'Action': 'FindItem',
          'Content-Type': 'application/json; charset=utf-8',
          'Accept': 'application/json',
          'X-Req-Source': 'Calendar',
          'X-OWA-UrlPostData': encodeURIComponent(findStr)
        };
        if (canary) headers['X-OWA-CANARY'] = canary;
        if (target.anchor) headers['X-AnchorMailbox'] = target.anchor;
        const owaRes = await fetch('/owa/service.svc?action=FindItem&app=Calendar', {
          method: 'POST',
          credentials: 'include',
          headers,
          body: findStr
        });
        calDiag.push('fi_' + target.label + ':' + owaRes.status);
        if (owaRes.ok) {
          const jsonBody = await owaRes.json();
          const items = extractOwaEvents(jsonBody);
          const rm = jsonBody?.Body?.ResponseMessages?.Items?.[0];
          if (items.length > 0) {
            collected = items;
            fetched = true;
          } else if (rm && rm.ResponseCode) {
            calDiag.push('fi_rc:' + rm.ResponseCode);
          }
        }
      } catch (_) {
        calDiag.push('fi_' + target.label + ':err');
      }
    }
  }

  // 5. Passive OWA cache fallback
  if (collected.length === 0 && window.__bbcOutlookCache && window.__bbcOutlookCache.eventResponses) {
    const cached = window.__bbcOutlookCache.eventResponses[calId] ||
      (targetEmail ? window.__bbcOutlookCache.eventResponses[targetEmail] : null) ||
      window.__bbcOutlookCache.eventResponses['default'];
    if (Array.isArray(cached) && cached.length > 0) {
      collected = extractOwaEvents(cached);
      calDiag.push('passive:' + collected.length);
    }
  }

  eventsByCalendar[calId] = collected;
  diagnostics.push(calId + '=>' + collected.length + ' [' + calDiag.join(',') + ']');
}

return JSON.stringify({ eventsByCalendar, diagnostics });
''';
  }

  /// Parses the discovered Outlook account email and calendar choices (personal,
  /// shared, and group). Every newly discovered calendar defaults to `isSelected: false`;
  /// previous selections are preserved only if the ID is in [previouslySelectedIds].
  static ({String? accountEmail, List<OutlookCalendarChoice> calendars})
      parseCalendarsResponse(
    dynamic raw, {
    Set<String> previouslySelectedIds = const {},
  }) {
    final decoded = _decodeJsonDynamic(raw);
    String? accountEmail;
    final seenIds = <String>{};
    final choices = <OutlookCalendarChoice>[];

    void addCandidate(Map<String, dynamic> item, {String? groupFallback}) {
      final nestedFolderId = item['FolderId'] is Map
          ? _stringKeyMap(item['FolderId'] as Map)['Id']
          : null;
      final id = _cleanNonEmpty(
        item['id'] ?? item['Id'] ?? nestedFolderId ?? item['CalendarId'],
      );
      final name = _cleanNonEmpty(
        item['name'] ??
            item['Name'] ??
            item['DisplayName'] ??
            item['CalendarName'],
      );
      if (id == null || name == null || !seenIds.add(id)) return;

      final colorHex = _normalizeColorHex(
        item['colorHex'] ??
            item['HexColor'] ??
            item['hexColor'] ??
            item['CalendarColor'],
      );

      final ownerObj = item['Owner'] ?? item['owner'] ?? item['MailboxOwner'];
      final ownerObjEmail = ownerObj is Map
          ? _cleanNonEmpty(
              _stringKeyMap(ownerObj)['Address'] ??
                  _stringKeyMap(ownerObj)['address'] ??
                  _stringKeyMap(ownerObj)['EmailAddress'] ??
                  _stringKeyMap(ownerObj)['SmtpAddress'],
            )
          : null;
      final itemOwnerLabel = _cleanNonEmpty(
            item['ownerEmail'] ??
                item['OwnerEmailAddress'] ??
                ownerObjEmail ??
                item['GroupSmtpAddress'] ??
                item['SmtpAddress'] ??
                item['groupName'] ??
                groupFallback,
          ) ??
          accountEmail;

      choices.add(
        OutlookCalendarChoice(
          id: id,
          name: name,
          colorHex: colorHex,
          isSelected: previouslySelectedIds.contains(id),
          accountEmail: itemOwnerLabel,
        ),
      );
    }

    void collectOwaGroups(dynamic groupsNode) {
      if (groupsNode is! List) return;
      for (final g in groupsNode) {
        if (g is! Map) continue;
        final gm = _stringKeyMap(g);
        final groupName = _cleanNonEmpty(
          gm['GroupName'] ?? gm['Name'] ?? gm['DisplayName'],
        );
        final cals = gm['Calendars'] ?? gm['CalendarFolders'] ?? gm['Folders'];
        if (cals is List) {
          for (final entry in cals) {
            if (entry is Map) {
              addCandidate(_stringKeyMap(entry), groupFallback: groupName);
            }
          }
        }
      }
    }

    if (decoded is Map) {
      final map = _stringKeyMap(decoded);
      accountEmail = _cleanNonEmpty(
        map['accountEmail'] ??
            map['email'] ??
            map['userPrincipalName'] ??
            map['UserEmailAddress'],
      );

      final directList = map['calendars'] ?? map['value'];
      if (directList is List) {
        for (final entry in directList) {
          if (entry is Map) addCandidate(_stringKeyMap(entry));
        }
      }

      collectOwaGroups(map['CalendarGroups']);
      final body = map['Body'];
      if (body is Map) {
        final bodyMap = _stringKeyMap(body);
        collectOwaGroups(bodyMap['CalendarGroups']);
        final responseMessages = bodyMap['ResponseMessages'];
        if (responseMessages is Map) {
          final items = _stringKeyMap(responseMessages)['Items'];
          if (items is List) {
            for (final msg in items) {
              if (msg is Map) {
                collectOwaGroups(_stringKeyMap(msg)['CalendarGroups']);
              }
            }
          }
        }
      }
    } else if (decoded is List) {
      for (final entry in decoded) {
        if (entry is Map) addCandidate(_stringKeyMap(entry));
      }
    }

    return (accountEmail: accountEmail, calendars: choices);
  }

  /// Extracts per-calendar fetch diagnostics emitted by [buildFetchEventsScript].
  static List<String> extractEventDiagnostics(dynamic raw) {
    final decoded = _decodeJsonDynamic(raw);
    if (decoded is! Map) return const [];
    final diag = _stringKeyMap(decoded)['diagnostics'];
    if (diag is! List) return const [];
    return diag.map((e) => e.toString()).toList();
  }

  /// Parses fetched Outlook calendar events keyed by calendar ID into [ICSEvent]s.
  static Map<String, List<ICSEvent>> parseEventsResponse(
    dynamic raw, {
    required Map<String, String> calendarNamesById,
  }) {
    final decoded = _decodeJsonDynamic(raw);
    if (decoded is! Map) return const {};

    final topMap = _stringKeyMap(decoded);
    final nestedEvents = topMap['eventsByCalendar'];
    final root = nestedEvents is Map ? _stringKeyMap(nestedEvents) : topMap;
    final result = <String, List<ICSEvent>>{};

    root.forEach((calendarId, rawEvents) {
      if (rawEvents is! List) return;
      final parsed = <ICSEvent>[];
      final seenIds = <String>{};

      for (final rawItem in rawEvents) {
        if (rawItem is! Map) continue;
        final item = _stringKeyMap(rawItem);
        final title = _cleanNonEmpty(item['Subject'] ?? item['subject']) ?? '';
        if (title.isEmpty) continue;

        final start = _parseOutlookDate(
          item['Start'] ??
              item['start'] ??
              item['StartWithTimeZone'] ??
              item['StartTime'],
        );
        if (start == null) continue;
        final isAllDay = item['IsAllDay'] == true ||
            item['isAllDay'] == true ||
            item['IsAllDayEvent'] == true;
        var end = _parseOutlookDate(
          item['End'] ??
              item['end'] ??
              item['EndWithTimeZone'] ??
              item['EndTime'],
        );
        if (end == null || !end.isAfter(start)) {
          end = isAllDay
              ? ZurichTime.addZurichDays(start, 1)
              : start.add(const Duration(hours: 1));
        }

        final rawLocation = item['Location'] ?? item['location'];
        String? location;
        if (rawLocation is Map) {
          location = _cleanNonEmpty(
            _stringKeyMap(rawLocation)['DisplayName'] ??
                _stringKeyMap(rawLocation)['displayName'],
          );
        } else {
          location = _cleanNonEmpty(rawLocation);
        }

        final notes = _cleanNonEmpty(
          item['BodyPreview'] ?? item['bodyPreview'] ?? item['Preview'],
        );

        final isCancelled =
            item['IsCancelled'] == true || item['isCancelled'] == true;

        final itemIdObj = item['ItemId'] is Map
            ? _stringKeyMap(item['ItemId'] as Map)['Id']
            : null;
        final rawId =
            _cleanNonEmpty(item['Id'] ?? item['id'] ?? itemIdObj) ??
                '${start.millisecondsSinceEpoch}-${title.hashCode}';
        final id = 'outlook-$calendarId-$rawId';
        if (!seenIds.add(id)) continue;

        parsed.add(
          ICSEvent(
            id: id,
            title: title,
            location: location,
            notes: notes,
            startDate: start,
            endDate: end,
            isAllDay: isAllDay,
            isCancelled: isCancelled,
          ),
        );
      }

      parsed.sort((a, b) => a.startDate.compareTo(b.startDate));
      result[calendarId] = parsed;
    });

    return result;
  }

  static dynamic _decodeJsonDynamic(dynamic raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed == 'null' || trimmed == 'undefined') {
        return null;
      }
      try {
        final first = jsonDecode(trimmed);
        if (first is String) {
          return jsonDecode(first);
        }
        return first;
      } catch (_) {
        return null;
      }
    }
    return raw;
  }

  static Map<String, dynamic> _stringKeyMap(Map raw) =>
      raw.map((k, v) => MapEntry(k.toString(), v));

  static String? _cleanNonEmpty(dynamic raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    return text.isEmpty ? null : text;
  }

  static String? _normalizeColorHex(dynamic raw) {
    final text = _cleanNonEmpty(raw);
    if (text == null) return null;
    final match = RegExp(r'^#?[0-9a-fA-F]{6}$').firstMatch(text);
    if (match == null) return null;
    return text.startsWith('#') ? text : '#$text';
  }

  static DateTime? _parseOutlookDate(dynamic raw) {
    if (raw is String) {
      return FlexibleDateParser.parse(raw);
    }
    if (raw is Map) {
      final map = _stringKeyMap(raw);
      final dt = _cleanNonEmpty(map['DateTime'] ?? map['dateTime']);
      if (dt == null) return null;
      final tz = _cleanNonEmpty(map['TimeZone'] ?? map['timeZone']) ?? '';
      final hasOffset = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(dt);
      if (!hasOffset && tz.toUpperCase() == 'UTC') {
        return FlexibleDateParser.parse('${dt}Z');
      }
      return FlexibleDateParser.parse(dt);
    }
    return null;
  }
}
