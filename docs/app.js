(function () {
  var cfg = window.ETWA_RELEASE_CONFIG || {};

  var strings = {
    de: {
      heroSubtitle:
        'Noten, Arbeitszeit, Stundenplan und SBB für deine Lehre. Alles bleibt lokal auf deinem Handy.',
      downloadCta: 'APK herunterladen',
      githubCta: 'GitHub Releases',
      androidOnlyNotice:
        'Vorerst nur für Android (ab 8.0). iOS folgt in ein paar Tagen.',
      featuresHeading: 'Funktionen',
      featGradesTitle: 'Noten & BMS',
      featGradesBody:
        'Berufsschule, Bbc und BMS mit Promotions-Check und Wunschnoten-Rechner.',
      featHoursTitle: 'Arbeitszeit',
      featHoursBody:
        'Tagesstempel, Gleitzeit, Ferien und Monatsabschlüsse direkt aus dem Extranet.',
      featCalendarTitle: 'Kalender',
      featCalendarBody:
        'TAM-Stundenplan, Outlook und Moodle in einer übersichtlichen Tagesansicht.',
      featCommuteTitle: 'SBB & Updates',
      featCommuteBody:
        'Live-Verbindungen, Wetter und direkte APK-Updates in der App.',
      installHeading: 'Installation',
      step1Body:
        'APK herunterladen und die Datei in deinem Browser oder Dateimanager antippen.',
      step2Body:
        'Falls Android fragt, für deinen Browser «Aus dieser Quelle zulassen» aktivieren.',
      step3Body:
        'App öffnen und Konten verbinden. Künftige Updates installierst du direkt in Etwa Time.',
      buildHeading: 'Build',
      keyVersion: 'Version',
      keyFile: 'Datei',
      keySystem: 'System',
      copyBtn: 'Kopieren',
      copiedBtn: 'Kopiert',
      privacyFooter: 'Keine eigenen Server. Alle Daten lokal.'
    },
    en: {
      heroSubtitle:
        'Grades, working hours, timetable and SBB for your apprenticeship. Everything stays local on your phone.',
      downloadCta: 'Download APK',
      githubCta: 'GitHub Releases',
      androidOnlyNotice:
        'Android only for now (8.0+). iOS coming in a few days.',
      featuresHeading: 'Features',
      featGradesTitle: 'Grades & BMS',
      featGradesBody:
        'Vocational school, Bbc and BMS with promotion status and target grade calculator.',
      featHoursTitle: 'Working Hours',
      featHoursBody:
        'Daily time tracking, flextime, vacation and monthly summaries straight from Extranet.',
      featCalendarTitle: 'Calendar',
      featCalendarBody:
        'TAM timetable, Outlook calendars and Moodle deadlines in one daily timeline.',
      featCommuteTitle: 'SBB & Updates',
      featCommuteBody:
        'Live train connections, weather and direct in-app APK updates.',
      installHeading: 'Install',
      step1Body:
        'Download the APK and tap the file in your browser or file manager.',
      step2Body:
        'If Android prompts you, turn on «Allow from this source» for your browser.',
      step3Body:
        'Open the app and connect your accounts. Future updates install directly inside Etwa Time.',
      buildHeading: 'Build',
      keyVersion: 'Version',
      keyFile: 'File',
      keySystem: 'System',
      copyBtn: 'Copy',
      copiedBtn: 'Copied',
      privacyFooter: 'No third-party backend. All data stays local.'
    }
  };

  // Strict German default unless explicitly switched by the user.
  var currentLang = 'de';
  try {
    var saved = localStorage.getItem('etwa_site_lang');
    if (saved === 'en' || saved === 'de') {
      currentLang = saved;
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
    var heroVerEl = document.getElementById('hero-version');
    var btnSizeEl = document.getElementById('btn-size');
    var versionEl = document.getElementById('meta-version');
    var sizeEl = document.getElementById('meta-size');
    var androidEl = document.getElementById('meta-min-android');
    var shaEl = document.getElementById('sha256-value');

    if (downloadBtn && cfg.directApkPath) {
      downloadBtn.href = cfg.directApkPath;
      downloadBtn.setAttribute('download', cfg.apkFilename || 'etwa-time-latest.apk');
    }
    if (cfg.version) {
      if (heroVerEl) heroVerEl.textContent = 'v' + cfg.version;
      if (versionEl) versionEl.textContent = cfg.version;
    }
    if (cfg.apkSizeLabel) {
      if (btnSizeEl) btnSizeEl.textContent = cfg.apkSizeLabel;
      if (sizeEl) sizeEl.textContent = cfg.apkSizeLabel;
    }
    if (androidEl && cfg.minAndroid) androidEl.textContent = cfg.minAndroid;
    if (shaEl) {
      shaEl.textContent = cfg.sha256 && cfg.sha256.length ? cfg.sha256 : '...';
    }
  }

  function resolveFromGitHub(repo) {
    var ghBtn = document.getElementById('github-link');
    var downloadBtn = document.getElementById('download-btn');
    var heroVerEl = document.getElementById('hero-version');
    var btnSizeEl = document.getElementById('btn-size');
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
              if (rel.tag_name) {
                var cleanVer = rel.tag_name.startsWith('v')
                  ? rel.tag_name.slice(1)
                  : rel.tag_name;
                if (heroVerEl) heroVerEl.textContent = 'v' + cleanVer;
                if (versionEl) versionEl.textContent = cleanVer;
              }
              if (asset.size) {
                var mb = formatMb(asset.size);
                if (btnSizeEl) btnSizeEl.textContent = mb;
                if (sizeEl) sizeEl.textContent = mb;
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
        // Keep self-hosted config values silently on offline/rate-limited requests.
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
        if (!text || text === '...' || !navigator.clipboard) return;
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
