import 'dart:convert';

import '../../core/flexible_parsing.dart';
import 'secure_token_store.dart';

/// Supported authentication portals for local-only encrypted credential storage.
enum LoginServiceKind {
  extranet('extranet'),
  moodle('moodle'),
  tamBms('tamBms'),
  tamVocational('tamVocational'),
  outlook('outlook');

  const LoginServiceKind(this.storageSuffix);

  final String storageSuffix;

  String get storageKey => 'bbc.local_cred.$storageSuffix';
}

/// Locally stored login credentials encrypted via [SecureTokenStoring].
class SavedLoginCredential {
  SavedLoginCredential({
    required this.username,
    required this.password,
    DateTime? updatedAt,
  }) : updatedAt = (updatedAt ?? DateTime.now()).toUtc();

  final String username;
  final String password;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'username': username,
        'password': password,
        'updatedAt': FlexibleDateParser.toIsoString(updatedAt),
      };

  static SavedLoginCredential? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final username = (json['username'] as String?)?.trim() ?? '';
    final password = json['password'] as String? ?? '';
    if (username.isEmpty || password.isEmpty) return null;
    final updatedAt =
        FlexibleDateParser.parse(json['updatedAt']) ?? DateTime.now().toUtc();
    return SavedLoginCredential(
      username: username,
      password: password,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedLoginCredential &&
          runtimeType == other.runtimeType &&
          username == other.username &&
          password == other.password &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(username, password, updatedAt);
}

/// Local-only encrypted credential vault backed by [SecureTokenStoring].
/// Credentials never leave the device except when injected into the user's
/// direct portal WebView or official login request.
class LocalCredentialStore {
  LocalCredentialStore(SecureTokenStoring tokenStore) : _tokenStore = tokenStore;

  final SecureTokenStoring _tokenStore;

  Future<void> save(
    LoginServiceKind kind,
    SavedLoginCredential credential,
  ) async {
    final trimmedUser = credential.username.trim();
    if (trimmedUser.isEmpty || credential.password.isEmpty) return;
    final normalized = SavedLoginCredential(
      username: trimmedUser,
      password: credential.password,
      updatedAt: credential.updatedAt,
    );
    await _tokenStore.saveJson(
      kind.storageKey,
      normalized,
      (c) => c.toJson(),
    );
  }

  Future<SavedLoginCredential?> load(LoginServiceKind kind) async {
    final raw = await _tokenStore.readString(kind.storageKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return SavedLoginCredential.fromJson(decoded);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> delete(LoginServiceKind kind) async {
    await _tokenStore.delete(kind.storageKey);
  }

  Future<void> clearAll() async {
    for (final kind in LoginServiceKind.values) {
      await _tokenStore.delete(kind.storageKey);
    }
  }

  Future<Set<LoginServiceKind>> savedServices() async {
    final result = <LoginServiceKind>{};
    for (final kind in LoginServiceKind.values) {
      final cred = await load(kind);
      if (cred != null) {
        result.add(kind);
      }
    }
    return result;
  }
}

/// Generates safe JavaScript helpers for WebView credential auto-fill and submission.
abstract final class WebLoginAutofill {
  /// Builds JS that fills visible username/email and password fields using the
  /// native HTMLInputElement setter + `input`/`change` events, submitting at most
  /// once per distinct URL and pausing if an error or MFA/OTP prompt is visible.
  static String fillAndSubmitScript({
    required String username,
    required String password,
    bool autoSubmit = true,
  }) {
    final userJson = jsonEncode(username);
    final passJson = jsonEncode(password);
    final autoSubmitLiteral = autoSubmit ? 'true' : 'false';

    return '''
(() => {
  const username = $userJson;
  const password = $passJson;
  const autoSubmit = $autoSubmitLiteral;

  const isVisible = (el) => {
    if (!el || el.disabled || el.readOnly) return false;
    if (el.getClientRects().length === 0) return false;
    const style = window.getComputedStyle(el);
    return style.visibility !== 'hidden' && style.display !== 'none' && style.opacity !== '0';
  };

  const setNativeValue = (el, value) => {
    const proto = window.HTMLInputElement && window.HTMLInputElement.prototype;
    const desc = proto ? Object.getOwnPropertyDescriptor(proto, 'value') : null;
    if (desc && typeof desc.set === 'function') {
      desc.set.call(el, value);
    } else {
      el.value = value;
    }
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  };

  const hasVisibleError = () => {
    const errNodes = document.querySelectorAll('.alert-danger, .error, .form-error, #passwordError, #usernameError, .text-danger, [role="alert"]');
    for (const node of errNodes) {
      if (!isVisible(node)) continue;
      const txt = (node.innerText || node.textContent || '').trim();
      if (txt.length > 0) return true;
    }
    return false;
  };

  const hasVisibleMfaPrompt = () => {
    const otpInput = Array.from(document.querySelectorAll(
      'input[autocomplete="one-time-code"], input[name*="otp" i], input[name*="mfa" i], input[name*="totp" i], input[id*="otc" i], input[name="otc"]'
    )).some(isVisible);
    if (otpInput) return true;

    const mfaHeading = document.querySelector('#idDiv_SAOTCS_Title, #idRichContext_DisplaySign, #idDiv_SAOTCAS_Title, [data-testid="mfaPrompt"]');
    if (mfaHeading && isVisible(mfaHeading)) return true;

    const bodyText = ((document.body && document.body.innerText) || '').toLowerCase();
    return /authenticator|two-factor|2fa|verification code|bestätigungscode|einmalcode|approve sign-in|genehmigen sie|number matching/.test(bodyText);
  };

  const userSelectors = [
    'input[type="email"]',
    'input[name="loginfmt"]',
    'input[name="username"]',
    'input[name="user"]',
    'input[id*="user" i]',
    'input[type="text"]'
  ];

  let userInput = null;
  for (const selector of userSelectors) {
    const candidates = Array.from(document.querySelectorAll(selector)).filter((el) => {
      if (!isVisible(el)) return false;
      const nameId = ((el.name || '') + ' ' + (el.id || '') + ' ' + (el.autocomplete || '')).toLowerCase();
      if (/search|otp|mfa|totp|one-time-code|otc|captcha/.test(nameId)) return false;
      return true;
    });
    if (candidates.length > 0) {
      userInput = candidates[0];
      break;
    }
  }

  const passInput = Array.from(document.querySelectorAll('input[type="password"]')).find(isVisible) || null;

  if (!userInput && !passInput) {
    return 'no_fields';
  }

  if (hasVisibleMfaPrompt()) {
    return 'paused_mfa';
  }

  let filledAny = false;
  if (userInput && username) {
    if ((userInput.value || '') !== username) {
      setNativeValue(userInput, username);
    }
    filledAny = true;
  }
  if (passInput && password) {
    if ((passInput.value || '') !== password) {
      setNativeValue(passInput, password);
    }
    filledAny = true;
  }

  if (!filledAny) {
    return 'no_values';
  }
  if (!autoSubmit) {
    return 'filled';
  }
  if (hasVisibleError()) {
    return 'paused_error';
  }

  const urlKey = location.origin + location.pathname;
  window.__bbcAutofilledUrls = window.__bbcAutofilledUrls || {};
  if (window.__bbcAutofilledUrls[urlKey]) {
    return 'already_submitted';
  }

  const targetEl = passInput || userInput;
  const form = targetEl ? targetEl.closest('form') : document.querySelector('form');
  const submitBtn = Array.from((form || document).querySelectorAll(
    'button[type="submit"], input[type="submit"], #idSIButton9, button[name="login"], button[id*="submit" i]'
  )).find(isVisible) || null;

  if (!form && !submitBtn) {
    return 'filled';
  }

  window.__bbcAutofilledUrls[urlKey] = true;
  setTimeout(() => {
    try {
      if (submitBtn) {
        submitBtn.click();
      } else if (form && typeof form.requestSubmit === 'function') {
        form.requestSubmit();
      } else if (form) {
        form.submit();
      }
    } catch (_) {}
  }, 120);
  return 'submitted';
})();
''';
  }

  /// Extracts currently visible username and password values from the page if present.
  static const String extractSubmittedCredentialsScript = r'''
(() => {
  const isVisible = (el) => el && !el.disabled && el.getClientRects().length > 0;
  const userSelectors = [
    'input[type="email"]',
    'input[name="loginfmt"]',
    'input[name="username"]',
    'input[name="user"]',
    'input[id*="user" i]',
    'input[type="text"]'
  ];
  let username = '';
  for (const sel of userSelectors) {
    const el = Array.from(document.querySelectorAll(sel)).find(isVisible);
    if (el && (el.value || '').trim()) {
      username = el.value.trim();
      break;
    }
  }
  const passEl = Array.from(document.querySelectorAll('input[type="password"]')).find(isVisible);
  const password = passEl ? (passEl.value || '') : '';
  return JSON.stringify({ username, password });
})();
''';
}
