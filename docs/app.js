(function () {
  var cfg = window.ETWA_RELEASE_CONFIG || {};

  var strings = {
    de: {
      homePageTitle: 'Etwa Time: Android APK',
      privacyPageTitle: 'Datenschutz: Etwa Time',
      navDownload: 'Download',
      navPrivacy: 'Datenschutz',
      bylinePrefix: 'von etwa',
      makerLead:
        'Ich hatte keine Lust mehr auf fünf verschiedene Seiten für Extranet, Moodle, TAM, Arbeitszeit und SBB. Also hab ich alles in eine kleine App gepackt.',
      makerSub:
        'Alles bleibt lokal auf deinem Handy. Kein eigener Server, kein Account bei mir.',
      downloadCta: 'APK herunterladen',
      tapHint: 'hier tippen',
      githubCta: 'GitHub Releases',
      androidOnlyNotice: 'Vorerst nur für Android. iOS kommt in ein paar Tagen.',
      whatsInHeading: 'Was drin steckt',
      feat1:
        'Noten für Berufsschule, Bbc und BMS (mit Promotions-Check und Rechner)',
      feat2: 'Arbeitszeit, Gleitzeit und Ferien direkt aus dem Extranet',
      feat3: 'Kalender mit TAM-Stundenplan, Outlook und Moodle',
      feat4: 'SBB-Verbindungen, Wetter und direkte Updates in der App',
      installHeading: 'Kurz zur Installation',
      step1Body: 'APK oben herunterladen und antippen.',
      step2Body:
        'Falls Android meckert: für deinen Browser «Aus dieser Quelle zulassen» einschalten.',
      step3Body:
        'Öffnen, Konten verbinden, fertig. Neue Updates meldet Etwa Time danach selbst.',
      techSlipSummary: 'Build-Infos & SHA-256',
      keyVersion: 'Version',
      keyFile: 'Grösse',
      keySystem: 'System',
      copyBtn: 'Kopieren',
      copiedBtn: 'Kopiert',
      madeBy: 'gemacht von etwa',
      privacyFooter: 'keine tracker, keine server',
      privacyTitle: 'Datenschutz',
      privacyLead:
        'Kurz gesagt: Etwa Time hat keinen eigenen Server, keine Nutzerkonten bei mir und kein Tracking. Deine Daten bleiben lokal auf deinem Handy.',
      privacyLocalHeading: 'Was lokal auf deinem Gerät liegt',
      privacyLocal1:
        'Zugangsdaten und Sitzungs-Cookies für Extranet, Moodle, TAM und Outlook werden lokal und verschlüsselt gespeichert (Android Keystore / EncryptedSharedPreferences).',
      privacyLocal2:
        'Noten, Stundenplan, Arbeitszeiten, SBB-Verbindungen und Einstellungen liegen ausschliesslich im lokalen App-Speicher.',
      privacyLocal3:
        'Du kannst jederzeit alles auf einmal löschen unter Einstellungen -> Allgemein -> Alle lokalen Daten löschen (oder durch Deinstallieren der App).',
      privacyThirdHeading: 'Direkte Verbindungen zu Drittanbietern',
      privacyThirdIntro:
        'Wenn du ein Konto verbindest oder Daten aktualisierst, verbindet sich dein Gerät direkt mit diesen Diensten (dabei sehen die jeweiligen Anbieter technisch bedingt deine IP-Adresse):',
      privacyThird1: 'BBCAG Extranet & Moodle (Noten, Arbeitszeit, Kurse und Login)',
      privacyThird2: 'TAM Intranet (Stundenplan und BMS-Noten, falls verbunden)',
      privacyThird3: 'Microsoft 365 / Outlook (Kalender und Login, falls verbunden)',
      privacyThird4:
        'OpenData Transport / SBB (transport.opendata.ch für Fahrpläne) und MeteoSwiss / Open-Meteo (Wetter)',
      privacyThird5:
        'GitHub Pages & GitHub Releases (curvynes.github.io und api.github.com für diese Website und den In-App-Update-Check)',
      privacyPermsHeading: 'Berechtigungen unter Android',
      privacyPerm1:
        'Internet: zum Abrufen deiner verbundenen Konten, SBB-Daten, Wetter und App-Updates.',
      privacyPerm2:
        'Kalender (optional): nur wenn du lokale Gerätekalender im App-Kalender einblenden möchtest.',
      privacyPerm3:
        'Mitteilungen (optional): für Erinnerungen an Termine, Lektionen oder Pendelverbindungen.',
      privacyPerm4:
        'Pakete installieren (optional): nur wenn du ein Update direkt in der App installierst.',
      privacyNoteHeading: 'Hinweis & Kontakt',
      privacyDisclaimer:
        'Etwa Time ist ein unabhängiges, inoffizielles Lernenden-Projekt von etwa und steht in keiner offiziellen Verbindung zu BBCAG, TAM, SBB oder Microsoft.',
      privacyContactPrefix: 'Fragen, Fehler oder Hinweise kannst du jederzeit über',
      privacyContactMid: 'melden. Der Quellcode liegt öffentlich auf',
      privacyContactEnd: '.'
    },
    en: {
      homePageTitle: 'Etwa Time: Android APK',
      privacyPageTitle: 'Privacy: Etwa Time',
      navDownload: 'Download',
      navPrivacy: 'Privacy',
      bylinePrefix: 'by etwa',
      makerLead:
        'I got tired of juggling five different tabs for Extranet, Moodle, TAM, work hours and SBB trains. So I stuffed it all into one small app.',
      makerSub:
        'Everything stays local on your phone. No backend, no account with me.',
      downloadCta: 'Download APK',
      tapHint: 'tap here',
      githubCta: 'GitHub Releases',
      androidOnlyNotice: 'Android only for now. iOS drops in a few days.',
      whatsInHeading: 'What is inside',
      feat1:
        'Grades for vocational school, Bbc and BMS (with promotion check & calculator)',
      feat2: 'Work hours, flextime and vacation balances straight from Extranet',
      feat3: 'Calendar merging TAM timetable, Outlook and Moodle',
      feat4: 'Live SBB trains, weather and direct in-app APK updates',
      installHeading: 'Quick install notes',
      step1Body: 'Download the APK above and tap it.',
      step2Body:
        'If Android asks: toggle «Allow from this source» for your browser.',
      step3Body:
        'Open it, connect your accounts, done. Future updates show up right inside Etwa Time.',
      techSlipSummary: 'Build info & SHA-256',
      keyVersion: 'Version',
      keyFile: 'Size',
      keySystem: 'System',
      copyBtn: 'Copy',
      copiedBtn: 'Copied',
      madeBy: 'made by etwa',
      privacyFooter: 'no trackers, no servers',
      privacyTitle: 'Privacy',
      privacyLead:
        'Short version: Etwa Time has no backend server, no accounts with me, and no tracking. Your data stays locally on your phone.',
      privacyLocalHeading: 'What stays locally on your device',
      privacyLocal1:
        'Credentials and session cookies for Extranet, Moodle, TAM and Outlook are stored locally and encrypted (Android Keystore / EncryptedSharedPreferences).',
      privacyLocal2:
        'Grades, timetable, work hours, SBB connections and preferences live exclusively in your local app storage.',
      privacyLocal3:
        'You can wipe everything at once anytime under Settings -> General -> Delete all local data (or by uninstalling the app).',
      privacyThirdHeading: 'Direct connections to third-party services',
      privacyThirdIntro:
        'When you connect an account or refresh data, your device connects directly to these services (they naturally see your IP address as part of standard requests):',
      privacyThird1: 'BBCAG Extranet & Moodle (grades, work hours, courses and sign-in)',
      privacyThird2: 'TAM Intranet (timetable and BMS grades, if connected)',
      privacyThird3: 'Microsoft 365 / Outlook (calendar and sign-in, if connected)',
      privacyThird4:
        'OpenData Transport / SBB (transport.opendata.ch for schedules) and MeteoSwiss / Open-Meteo (weather)',
      privacyThird5:
        'GitHub Pages & GitHub Releases (curvynes.github.io and api.github.com for this site and in-app update checks)',
      privacyPermsHeading: 'Android permissions',
      privacyPerm1:
        'Internet: to fetch data from your connected accounts, SBB timetables, weather and app updates.',
      privacyPerm2:
        'Calendar (optional): only if you choose to show local device calendars inside the app.',
      privacyPerm3:
        'Notifications (optional): for reminders about classes, events or commute connections.',
      privacyPerm4:
        'Install packages (optional): only when you install an app update from inside the app.',
      privacyNoteHeading: 'Disclaimer & contact',
      privacyDisclaimer:
        'Etwa Time is an independent, unofficial student project by etwa and is not officially affiliated with BBCAG, TAM, SBB or Microsoft.',
      privacyContactPrefix: 'Questions, bugs or feedback can be submitted anytime via',
      privacyContactMid: '. The source code is public on',
      privacyContactEnd: '.'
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
    var page = document.body ? document.body.getAttribute('data-page') : 'home';
    document.title =
      page === 'privacy' ? dict.privacyPageTitle : dict.homePageTitle;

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
    var filenameEl = document.getElementById('meta-filename');
    var sizeEl = document.getElementById('meta-size');
    var sizeDetailEl = document.getElementById('meta-size-detail');
    var versionEl = document.getElementById('meta-version');
    var androidEl = document.getElementById('meta-min-android');
    var androidDetailEl = document.getElementById('meta-min-detail');
    var shaEl = document.getElementById('sha256-value');

    var apkName = cfg.apkFilename || 'etwa-time-latest.apk';
    if (downloadBtn && cfg.directApkPath) {
      downloadBtn.href = cfg.directApkPath;
      downloadBtn.setAttribute('download', apkName);
    }
    if (filenameEl) filenameEl.textContent = apkName;
    if (cfg.version) {
      if (heroVerEl) heroVerEl.textContent = 'v' + cfg.version;
      if (versionEl) versionEl.textContent = cfg.version;
    }
    if (cfg.apkSizeLabel) {
      if (sizeEl) sizeEl.textContent = cfg.apkSizeLabel;
      if (sizeDetailEl) sizeDetailEl.textContent = cfg.apkSizeLabel;
    }
    if (cfg.minAndroid) {
      if (androidEl) androidEl.textContent = cfg.minAndroid;
      if (androidDetailEl) androidDetailEl.textContent = cfg.minAndroid;
    }
    if (shaEl) {
      shaEl.textContent = cfg.sha256 && cfg.sha256.length ? cfg.sha256 : '...';
    }
  }

  function parseSemver(raw) {
    if (!raw) return null;
    var s = String(raw).trim();
    if (s.startsWith('v') || s.startsWith('V')) s = s.slice(1);
    var plusIdx = s.indexOf('+');
    if (plusIdx >= 0) s = s.slice(0, plusIdx);
    var dashIdx = s.indexOf('-');
    var mainPart = dashIdx >= 0 ? s.slice(0, dashIdx) : s;
    var prePart = dashIdx >= 0 ? s.slice(dashIdx + 1) : '';
    var mainSegs = mainPart.split('.');
    var major = parseInt(mainSegs[0] || '0', 10);
    var minor = parseInt(mainSegs[1] || '0', 10);
    var patch = parseInt(mainSegs[2] || '0', 10);
    if (isNaN(major) || isNaN(minor) || isNaN(patch)) return null;
    return {
      major: major,
      minor: minor,
      patch: patch,
      pre: prePart ? prePart.split('.') : []
    };
  }

  function compareSemver(a, b) {
    if (!a && !b) return 0;
    if (!a) return -1;
    if (!b) return 1;
    if (a.major !== b.major) return a.major - b.major;
    if (a.minor !== b.minor) return a.minor - b.minor;
    if (a.patch !== b.patch) return a.patch - b.patch;
    var aHasPre = a.pre.length > 0;
    var bHasPre = b.pre.length > 0;
    if (!aHasPre && !bHasPre) return 0;
    if (!aHasPre) return 1;
    if (!bHasPre) return -1;
    var len = Math.max(a.pre.length, b.pre.length);
    for (var i = 0; i < len; i++) {
      if (i >= a.pre.length) return -1;
      if (i >= b.pre.length) return 1;
      var sa = a.pre[i];
      var sb = b.pre[i];
      var na = /^\d+$/.test(sa) ? parseInt(sa, 10) : null;
      var nb = /^\d+$/.test(sb) ? parseInt(sb, 10) : null;
      if (na !== null && nb !== null) {
        if (na !== nb) return na - nb;
      } else if (na !== null) {
        return -1;
      } else if (nb !== null) {
        return 1;
      } else if (sa !== sb) {
        return sa < sb ? -1 : 1;
      }
    }
    return 0;
  }

  function resolveFromGitHub(repo) {
    var ghBtn = document.getElementById('github-link');
    var downloadBtn = document.getElementById('download-btn');
    var heroVerEl = document.getElementById('hero-version');
    var filenameEl = document.getElementById('meta-filename');
    var sizeEl = document.getElementById('meta-size');
    var sizeDetailEl = document.getElementById('meta-size-detail');
    var versionEl = document.getElementById('meta-version');
    var shaEl = document.getElementById('sha256-value');

    if (ghBtn) {
      ghBtn.href = 'https://github.com/' + repo + '/releases';
      ghBtn.classList.remove('is-hidden');
    }

    fetch('https://api.github.com/repos/' + repo + '/releases?per_page=30', {
      headers: { Accept: 'application/vnd.github+json' }
    })
      .then(function (res) {
        if (!res.ok) throw new Error('HTTP ' + res.status);
        return res.json();
      })
      .then(function (releases) {
        if (!Array.isArray(releases)) return;
        var best = null;
        for (var i = 0; i < releases.length; i++) {
          var rel = releases[i];
          if (!rel || rel.draft) continue;
          var assets = Array.isArray(rel.assets) ? rel.assets : [];
          var apkAsset = null;
          for (var j = 0; j < assets.length; j++) {
            var asset = assets[j];
            if (
              asset &&
              asset.name &&
              asset.name.toLowerCase().endsWith('.apk') &&
              asset.browser_download_url
            ) {
              apkAsset = asset;
              break;
            }
          }
          if (!apkAsset) continue;

          var parsedVer = parseSemver(rel.tag_name || apkAsset.name);
          var ts = Date.parse(rel.published_at || rel.created_at || '') || 0;
          var cmp = best ? compareSemver(parsedVer, best.parsedVer) : 1;
          if (!best || cmp > 0 || (cmp === 0 && ts > best.ts)) {
            best = {
              rel: rel,
              asset: apkAsset,
              parsedVer: parsedVer,
              ts: ts
            };
          }
        }

        if (!best) return;
        var chosenRel = best.rel;
        var chosenAsset = best.asset;

        if (downloadBtn) {
          downloadBtn.href = chosenAsset.browser_download_url;
          downloadBtn.setAttribute('download', chosenAsset.name);
        }
        if (filenameEl) filenameEl.textContent = chosenAsset.name;
        if (chosenRel.tag_name) {
          var cleanVer = chosenRel.tag_name.startsWith('v')
            ? chosenRel.tag_name.slice(1)
            : chosenRel.tag_name;
          if (heroVerEl) heroVerEl.textContent = 'v' + cleanVer;
          if (versionEl) versionEl.textContent = cleanVer;
        }
        if (chosenAsset.size) {
          var mb = formatMb(chosenAsset.size);
          if (sizeEl) sizeEl.textContent = mb;
          if (sizeDetailEl) sizeDetailEl.textContent = mb;
        }
        var bodySha = extractSha256(chosenRel.body || '');
        if (shaEl && bodySha) {
          shaEl.textContent = bodySha;
        }
      })
      .catch(function () {
        // Keep self-hosted config values silently on offline/rate-limited requests.
      });
  }

  document.addEventListener('DOMContentLoaded', function () {
    applyLang(currentLang);

    var langBtns = document.querySelectorAll('.lang-btn');
    for (var i = 0; i < langBtns.length; i++) {
      langBtns[i].addEventListener('click', function () {
        applyLang(this.getAttribute('data-lang'));
      });
    }

    if (document.getElementById('download-btn')) {
      bindStaticMeta();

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
    }
  });
})();
