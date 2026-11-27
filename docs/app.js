(function () {
  var cfg = window.ETWA_RELEASE_CONFIG || {};

  var strings = {
    de: {
      heroSubtitle:
        'Noten, Arbeitszeit, Stundenplan, Kurse & SBB-Verbindungen an einem Ort — 100% lokal auf deinem Gerät.',
      downloadCta: 'Android APK herunterladen',
      githubCta: 'GitHub Releases',
      androidOnlyNotice: 'Aktuell nur für Android — iOS folgt in wenigen Tagen.',
      featGradesTitle: 'Noten & BMS-Check',
      featGradesBody:
        'Berufsschule, Bbc und BMS übersichtlich mit Promotions-Check und Wunschnoten-Rechner.',
      featHoursTitle: 'Arbeitszeit',
      featHoursBody:
        'Tagesstempel, Gleitzeit, Ferien-Saldi und Monatsabschlüsse direkt aus dem Extranet.',
      featCalendarTitle: 'Kalender & Stundenplan',
      featCalendarBody:
        'TAM-Lektionen, Outlook, Moodle-Abgaben und Ausfälle in einer sauberen Tagesansicht.',
      featCommuteTitle: 'SBB & In-App Updates',
      featCommuteBody:
        'Live-Zugsverbindungen, Wetter und automatische APK-Updates bei neuen Releases.',
      installHeading: 'Installation auf Android (3 Schritte)',
      step1Title: 'APK herunterladen',
      step1Body:
        'Tippe oben auf «Android APK herunterladen» und warte, bis die Datei geladen ist.',
      step2Title: 'Installation erlauben',
      step2Body:
        'Falls Android fragt, aktiviere für deinen Browser «Aus dieser Quelle zulassen».',
      step3Title: 'Öffnen & verbinden',
      step3Body:
        'Extranet, Moodle, TAM oder SBB verbinden — spätere Updates installierst du direkt in der App.',
      shaLabel: 'APK SHA-256 Prüfsumme',
      copyBtn: 'Kopieren',
      copiedBtn: 'Kopiert',
      privacyFooter: 'Alle Daten bleiben lokal auf deinem Gerät.'
    },
    en: {
      heroSubtitle:
        'Grades, working hours, timetable, Moodle courses & SBB departures in one place — 100% local on your device.',
      downloadCta: 'Download Android APK',
      githubCta: 'GitHub Releases',
      androidOnlyNotice: 'Android only for now — iOS coming in a few days.',
      featGradesTitle: 'Grades & BMS Check',
      featGradesBody:
        'Vocational school, Bbc and BMS grades with promotion status and target grade calculator.',
      featHoursTitle: 'Working Hours',
      featHoursBody:
        'Daily time tracking, flextime, vacation balances and monthly summaries from Extranet.',
      featCalendarTitle: 'Calendar & Timetable',
      featCalendarBody:
        'TAM lessons, Outlook calendars, Moodle deadlines and cancellations in one timeline.',
      featCommuteTitle: 'SBB & In-App Updates',
      featCommuteBody:
        'Live train connections, weather and automatic APK updates on new releases.',
      installHeading: 'Install on Android (3 steps)',
      step1Title: 'Download the APK',
      step1Body:
        'Tap «Download Android APK» above and wait for the file to finish downloading.',
      step2Title: 'Allow installation',
      step2Body:
        'If Android prompts you, turn on «Allow from this source» for your browser.',
      step3Title: 'Open & connect',
      step3Body:
        'Connect Extranet, Moodle, TAM or SBB — future updates install directly inside the app.',
      shaLabel: 'APK SHA-256 Checksum',
      copyBtn: 'Copy',
      copiedBtn: 'Copied',
      privacyFooter: 'All data stays local on your device.'
    }
  };

  var currentLang = 'de';
  try {
    var saved = localStorage.getItem('etwa_site_lang');
    if (saved === 'en' || saved === 'de') {
      currentLang = saved;
    } else if (
      typeof navigator !== 'undefined' &&
      navigator.language &&
      !navigator.language.toLowerCase().startsWith('de')
    ) {
      currentLang = 'en';
    }
  } catch (_) {}

  function applyLang(lang) {
    currentLang = lang;
    try {
      localStorage.setItem('etwa_site_lang', lang);
    } catch (_) {}
    document.documentElement.lang = lang;

    var dict = strings[lang] || strings.de;
    var nodes = document.querySelectorAll('[data-i18n]');
    for (var i = 0; i < nodes.length; i++) {
      var key = nodes[i].getAttribute('data-i18n');
      if (dict[key]) {
        nodes[i].textContent = dict[key];
      }
    }

    var btns = document.querySelectorAll('.lang-btn');
    for (var j = 0; j < btns.length; j++) {
      btns[j].classList.toggle('is-active', btns[j].getAttribute('data-lang') === lang);
    }
  }

  function detectGitHubRepo() {
    if (cfg.githubRepo && cfg.githubRepo.trim().length > 0) {
      return cfg.githubRepo.trim();
    }
    if (typeof window === 'undefined' || !window.location) return '';
    var host = window.location.hostname || '';
    if (host.endsWith('.github.io')) {
      var owner = host.slice(0, host.indexOf('.github.io'));
      var segs = window.location.pathname.split('/').filter(Boolean);
      if (owner && segs.length > 0) {
        return owner + '/' + segs[0];
      }
    }
    return '';
  }

  function formatMb(bytes) {
    if (!bytes || bytes <= 0) return '';
    return (bytes / (1024 * 1024)).toFixed(1) + ' MB';
  }

  function extractSha256(text) {
    if (!text) return '';
    var match = /(?:sha-?256\s*[:=]\s*|\b)([a-f0-9]{64})\b/i.exec(text);
    return match ? match[1].toLowerCase() : '';
  }

  function bindStaticMeta() {
    var downloadBtn = document.getElementById('download-btn');
    var versionEl = document.getElementById('meta-version');
    var sizeEl = document.getElementById('meta-size');
    var androidEl = document.getElementById('meta-min-android');
    var shaEl = document.getElementById('sha256-value');

    if (downloadBtn && cfg.directApkPath) {
      downloadBtn.href = cfg.directApkPath;
      downloadBtn.setAttribute('download', cfg.apkFilename || 'etwa-time-latest.apk');
    }
    if (versionEl && cfg.version) versionEl.textContent = 'v' + cfg.version;
    if (sizeEl && cfg.apkSizeLabel) sizeEl.textContent = cfg.apkSizeLabel;
    if (androidEl && cfg.minAndroid) androidEl.textContent = cfg.minAndroid;
    if (shaEl) {
      shaEl.textContent = cfg.sha256 && cfg.sha256.length ? cfg.sha256 : '—';
    }
  }

  function resolveFromGitHub(repo) {
    var ghBtn = document.getElementById('github-link');
    var downloadBtn = document.getElementById('download-btn');
    var versionEl = document.getElementById('meta-version');
    var sizeEl = document.getElementById('meta-size');
    var shaEl = document.getElementById('sha256-value');

    if (ghBtn) {
      ghBtn.href = 'https://github.com/' + repo + '/releases';
      ghBtn.classList.remove('is-hidden');
    }

    fetch('https://api.github.com/repos/' + repo + '/releases?per_page=10', {
      headers: { Accept: 'application/vnd.github+json' }
    })
      .then(function (res) {
        if (!res.ok) throw new Error('HTTP ' + res.status);
        return res.json();
      })
      .then(function (releases) {
        if (!Array.isArray(releases)) return;
        for (var i = 0; i < releases.length; i++) {
          var rel = releases[i];
          if (!rel || rel.draft) continue;
          var assets = Array.isArray(rel.assets) ? rel.assets : [];
          for (var j = 0; j < assets.length; j++) {
            var asset = assets[j];
            if (
              asset &&
              asset.name &&
              asset.name.toLowerCase().endsWith('.apk') &&
              asset.browser_download_url
            ) {
              if (downloadBtn) {
                downloadBtn.href = asset.browser_download_url;
                downloadBtn.setAttribute('download', asset.name);
              }
              if (versionEl && rel.tag_name) {
                versionEl.textContent = rel.tag_name.startsWith('v')
                  ? rel.tag_name
                  : 'v' + rel.tag_name;
              }
              if (sizeEl && asset.size) {
                sizeEl.textContent = formatMb(asset.size);
              }
              var bodySha = extractSha256(rel.body || '');
              if (shaEl && bodySha) {
                shaEl.textContent = bodySha;
              }
              return;
            }
          }
        }
      })
      .catch(function () {
        // Keep fallback self-hosted/config values silently if offline or rate-limited.
      });
  }

  document.addEventListener('DOMContentLoaded', function () {
    applyLang(currentLang);
    bindStaticMeta();

    var langBtns = document.querySelectorAll('.lang-btn');
    for (var i = 0; i < langBtns.length; i++) {
      langBtns[i].addEventListener('click', function () {
        applyLang(this.getAttribute('data-lang'));
      });
    }

    var copyBtn = document.getElementById('copy-sha-btn');
    var shaEl = document.getElementById('sha256-value');
    if (copyBtn && shaEl) {
      copyBtn.addEventListener('click', function () {
        var text = (shaEl.textContent || '').trim();
        if (!text || text === '—' || !navigator.clipboard) return;
        navigator.clipboard.writeText(text).then(function () {
          var dict = strings[currentLang] || strings.de;
          copyBtn.textContent = dict.copiedBtn;
          setTimeout(function () {
            copyBtn.textContent = dict.copyBtn;
          }, 1800);
        });
      });
    }

    var repo = detectGitHubRepo();
    if (repo) {
      resolveFromGitHub(repo);
    }
  });
})();
