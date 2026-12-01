import '../../core/core.dart';
import '../../domain/domain.dart';
import 'tam_to_extranet_sync_service.dart';

enum ExtranetWebPageState {
  loading,
  needsLogin,
  gradeBookReady,
  unknown,
}

enum ExtranetWebFillStatus {
  submitted,
  filledNeedsSave,
  moduleNotFound,
  formNotFound,
  alreadyVisible,
  needsLogin,
  error,
}

class ExtranetWebFillResult {
  const ExtranetWebFillResult({
    required this.status,
    this.message,
    this.filledFields = const [],
  });

  final ExtranetWebFillStatus status;
  final String? message;
  final List<String> filledFields;

  static ExtranetWebFillResult fromJsResult(dynamic raw) {
    if (raw is! Map) {
      return ExtranetWebFillResult(
        status: ExtranetWebFillStatus.error,
        message: raw?.toString(),
      );
    }

    final rawStatus = (raw['status']?.toString() ?? '').trim();
    final status = switch (rawStatus) {
      'submitted' => ExtranetWebFillStatus.submitted,
      'filledNeedsSave' => ExtranetWebFillStatus.filledNeedsSave,
      'moduleNotFound' => ExtranetWebFillStatus.moduleNotFound,
      'formNotFound' => ExtranetWebFillStatus.formNotFound,
      'alreadyVisible' => ExtranetWebFillStatus.alreadyVisible,
      'needsLogin' => ExtranetWebFillStatus.needsLogin,
      _ => ExtranetWebFillStatus.error,
    };

    final rawFields = raw['filledFields'];
    final fields = rawFields is List
        ? rawFields.map((e) => e.toString()).where((s) => s.isNotEmpty).toList()
        : const <String>[];

    return ExtranetWebFillResult(
      status: status,
      message: raw['message']?.toString(),
      filledFields: fields,
    );
  }
}

/// Pure-Dart payload builder, result parser, and async JavaScript scripts executed via
/// `IsolatedWebViewController.callAsyncJavaScript` to fill Extranet GradeBook forms inside WebView
/// without relying on a write REST API.
abstract final class ExtranetWebViewAutomation {
  static ExtranetWebPageState parsePageState(dynamic raw) {
    if (raw is Map) {
      final state = (raw['state']?.toString() ?? '').trim();
      switch (state) {
        case 'needsLogin':
          return ExtranetWebPageState.needsLogin;
        case 'gradeBookReady':
          return ExtranetWebPageState.gradeBookReady;
        case 'loading':
          return ExtranetWebPageState.loading;
      }
    }
    return ExtranetWebPageState.unknown;
  }

  static Map<String, dynamic> buildPayload(
    TamSyncCandidate candidate, {
    required bool autoSubmit,
  }) {
    final targetName =
        (candidate.target?.moduleName ?? candidate.subjectName).trim();
    final modNum = candidate.target?.moduleNumber ??
        GradeAggregationHelper.extractModuleNumber(targetName) ??
        GradeAggregationHelper.extractModuleNumber(candidate.subjectName) ??
        '';
    final canonical = TAMSubjectNormalizer.canonicalSubject(targetName);
    final weight = candidate.resolvedWeight ?? candidate.tamGrade.weight ?? 1.0;
    final created = candidate.tamGrade.createdAt;
    var dateIso = '';
    var dateSwiss = '';
    if (created != null) {
      final z = ZurichTime.toZurich(created);
      final y = z.year.toString().padLeft(4, '0');
      final m = z.month.toString().padLeft(2, '0');
      final d = z.day.toString().padLeft(2, '0');
      dateIso = '$y-$m-$d';
      dateSwiss = '$d.$m.$y';
    }

    return <String, dynamic>{
      'moduleName': targetName,
      'moduleNumber': modNum,
      'canonicalSubject': canonical,
      'grade': _formatGradeInput(candidate.tamGrade.grade),
      'gradeFixed2': candidate.tamGrade.grade.toStringAsFixed(2),
      'weight': weight,
      'weightDisplay': GradeWeight.format(weight),
      'comment': (candidate.tamGrade.comment ?? '').trim(),
      'dateIso': dateIso,
      'dateSwiss': dateSwiss,
      'semester': (candidate.tamGrade.semester ?? '').trim(),
      'autoSubmit': autoSubmit,
    };
  }

  static String _formatGradeInput(double grade) {
    final fixed2 = grade.toStringAsFixed(2);
    if (fixed2.endsWith('0')) {
      return grade.toStringAsFixed(1);
    }
    return fixed2;
  }

  /// Detects whether the current WebView document is a login prompt or an Extranet GradeBook page.
  static const String detectPageStateFunctionBody = r'''
const href = (window.location && window.location.href ? window.location.href : '').toLowerCase();
if (!document || !document.body) {
  return { state: 'loading', url: href };
}
const textLen = (document.body.innerText || '').trim().length;
const pwd = document.querySelector('input[type="password"]');
if (href.includes('account.bbcag.ch') || href.includes('/oauth/') || href.includes('/login') || pwd) {
  return { state: 'needsLogin', url: href };
}
if (textLen === 0) {
  return { state: 'loading', url: href };
}
if (href.includes('extranet.bbcag.ch') || href.includes('gradebook') || href.includes('noten')) {
  const hasContent = document.querySelectorAll('table, mat-card, app-root, input, button, a').length > 2;
  return { state: hasContent ? 'gradeBookReady' : 'loading', url: href };
}
return { state: 'unknown', url: href };
''';

  /// Async JS function body expecting top-level named arguments matching `buildPayload(...)`.
  /// Traverses document + open Shadow DOM, opens target module's add-grade form if needed,
  /// fills grade, weight, comment, date & semester via native value setters + input/change events,
  /// and optionally submits or highlights the Save button.
  static const String fillGradeFunctionBody = r'''
const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));
const norm = (s) => String(s || '')
  .toLowerCase()
  .normalize('NFD')
  .replace(/[\u0300-\u036f]/g, '')
  .replace(/[^a-z0-9]+/g, ' ')
  .trim();

const isVisible = (el) => {
  if (!el || typeof el.getBoundingClientRect !== 'function') return false;
  const style = window.getComputedStyle(el);
  if (style && (style.display === 'none' || style.visibility === 'hidden' || style.opacity === '0')) {
    return false;
  }
  const rect = el.getBoundingClientRect();
  return rect.width > 0 && rect.height > 0;
};

const queryAllDeep = (selector, root) => {
  const results = [];
  const visit = (node) => {
    if (!node || !node.querySelectorAll) return;
    try {
      const matched = node.querySelectorAll(selector);
      for (const item of matched) results.push(item);
    } catch (_) {}
    const all = node.querySelectorAll('*');
    for (const child of all) {
      if (child.shadowRoot) visit(child.shadowRoot);
    }
  };
  visit(root || document);
  return results;
};

const href = (window.location && window.location.href ? window.location.href : '').toLowerCase();
if (href.includes('account.bbcag.ch') || href.includes('/oauth/') || href.includes('/login') || document.querySelector('input[type="password"]')) {
  return { status: 'needsLogin', message: 'Login required' };
}

const setNativeValue = (el, val) => {
  if (!el) return false;
  const str = String(val == null ? '' : val);
  el.focus && el.focus();
  const tag = (el.tagName || '').toUpperCase();
  if (tag === 'SELECT') {
    const targetNorm = norm(str);
    const numTarget = parseFloat(str.replace(',', '.'));
    for (const opt of Array.from(el.options || [])) {
      const oVal = norm(opt.value);
      const oTxt = norm(opt.textContent);
      const oNum = parseFloat(String(opt.textContent || opt.value || '').replace(',', '.'));
      const oPct = !isNaN(numTarget) && String(opt.textContent || '').includes('%') && !isNaN(oNum) && Math.abs((oNum / 100) - numTarget) < 0.02;
      if (oVal === targetNorm || oTxt === targetNorm || (!isNaN(numTarget) && !isNaN(oNum) && Math.abs(oNum - numTarget) < 0.02) || oPct) {
        el.value = opt.value;
        el.dispatchEvent(new Event('input', { bubbles: true }));
        el.dispatchEvent(new Event('change', { bubbles: true }));
        el.dispatchEvent(new Event('blur', { bubbles: true }));
        return true;
      }
    }
    return false;
  }
  const proto = tag === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
  const desc = Object.getOwnPropertyDescriptor(proto, 'value');
  if (desc && desc.set) {
    desc.set.call(el, str);
  } else {
    el.value = str;
  }
  el.dispatchEvent(new Event('input', { bubbles: true }));
  el.dispatchEvent(new Event('change', { bubbles: true }));
  el.dispatchEvent(new Event('blur', { bubbles: true }));
  return true;
};

const fieldSignature = (el) => {
  const parts = [
    el.getAttribute('name'),
    el.getAttribute('id'),
    el.getAttribute('placeholder'),
    el.getAttribute('aria-label'),
    el.getAttribute('formcontrolname'),
    el.getAttribute('data-testid')
  ];
  const id = el.getAttribute('id');
  if (id) {
    const lbl = document.querySelector('label[for="' + id.replace(/"/g, '\\"') + '"]');
    if (lbl) parts.push(lbl.textContent);
  }
  const parentLabel = el.closest && el.closest('label, mat-form-field, .form-group, .field');
  if (parentLabel) parts.push(parentLabel.textContent);
  return norm(parts.join(' '));
};

const findGradeFormInputs = () => {
  const controls = queryAllDeep('input, textarea, select').filter((el) => {
    if (!isVisible(el) || el.disabled || el.readOnly) return false;
    const type = (el.getAttribute('type') || 'text').toLowerCase();
    return type !== 'hidden' && type !== 'search' && type !== 'checkbox' && type !== 'radio' && type !== 'button' && type !== 'submit';
  });
  let gradeInput = null;
  let weightInput = null;
  let commentInput = null;
  let dateInput = null;
  let semesterInput = null;

  for (const el of controls) {
    const sig = fieldSignature(el);
    const type = (el.getAttribute('type') || '').toLowerCase();
    if (!gradeInput && (sig.includes('note') || sig.includes('grade') || sig.includes('wert') || sig.includes('mark'))) {
      gradeInput = el;
      continue;
    }
    if (!weightInput && (sig.includes('gewicht') || sig.includes('weight') || sig.includes('faktor') || sig.includes('factor'))) {
      weightInput = el;
      continue;
    }
    if (!dateInput && (type === 'date' || sig.includes('datum') || sig.includes('date'))) {
      dateInput = el;
      continue;
    }
    if (!semesterInput && sig.includes('semester')) {
      semesterInput = el;
      continue;
    }
    if (!commentInput && (sig.includes('kommentar') || sig.includes('bemerkung') || sig.includes('beschreibung') || sig.includes('titel') || sig.includes('thema') || sig.includes('comment') || sig.includes('note ') || el.tagName === 'TEXTAREA')) {
      commentInput = el;
    }
  }
  if (!gradeInput) {
    gradeInput = controls.find((el) => {
      const min = parseFloat(el.getAttribute('min') || '');
      const max = parseFloat(el.getAttribute('max') || '');
      return (min === 1 && max === 6) || (el.getAttribute('type') || '').toLowerCase() === 'number';
    }) || null;
  }
  return { controls, gradeInput, weightInput, commentInput, dateInput, semesterInput };
};

const targetNum = String(moduleNumber || '').trim();
const targetNames = [norm(moduleName), norm(canonicalSubject)].filter((s) => s.length >= 2);
const matchesModuleText = (rawText) => {
  const t = norm(rawText);
  if (!t) return false;
  if (targetNum && new RegExp('(^|\\s)(modul\\s*|m\\s*)?' + targetNum + '(\\s|$)').test(t)) {
    return true;
  }
  for (const name of targetNames) {
    if (t === name || t.includes(name)) return true;
  }
  return false;
};

const findAddButtonIn = (container) => {
  const btns = queryAllDeep('button, a, [role="button"]', container).filter(isVisible);
  for (const btn of btns) {
    const label = norm([
      btn.textContent,
      btn.getAttribute('aria-label'),
      btn.getAttribute('title')
    ].join(' '));
    if (
      label.includes('note hinzufugen') ||
      label.includes('neue note') ||
      label.includes('hinzufugen') ||
      label.includes('add grade') ||
      label.includes('erfassen') ||
      label.includes('neu') ||
      (btn.textContent || '').trim() === '+'
    ) {
      return btn;
    }
  }
  return null;
};

let form = findGradeFormInputs();
if (!form.gradeInput) {
  const rows = queryAllDeep('tr, mat-row, mat-expansion-panel, mat-card, .card, li, section, article, div')
    .filter((el) => isVisible(el) && (el.textContent || '').length < 500 && matchesModuleText(el.textContent));
  rows.sort((a, b) => (a.textContent || '').length - (b.textContent || '').length);

  let clicked = false;
  for (const row of rows) {
    const addBtn = findAddButtonIn(row);
    if (addBtn) {
      addBtn.scrollIntoView({ behavior: 'smooth', block: 'center' });
      addBtn.click();
      clicked = true;
      break;
    }
  }
  if (!clicked && rows.length > 0) {
    rows[0].scrollIntoView({ behavior: 'smooth', block: 'center' });
    rows[0].click();
    await wait(500);
    const expandedBtn = findAddButtonIn(rows[0].parentElement || document) || findAddButtonIn(document);
    if (expandedBtn) {
      expandedBtn.click();
      clicked = true;
    }
  } else if (!clicked) {
    const globalAdd = findAddButtonIn(document);
    if (!globalAdd) {
      return { status: 'moduleNotFound', message: 'Target module not found on current Extranet view' };
    }
    globalAdd.click();
    clicked = true;
  }

  for (let attempt = 0; attempt < 14; attempt++) {
    await wait(250);
    form = findGradeFormInputs();
    if (form.gradeInput) break;
  }
}

if (!form.gradeInput) {
  return { status: 'formNotFound', message: 'Grade input form did not appear' };
}

const filled = [];
if (setNativeValue(form.gradeInput, grade)) filled.push('grade');
if (form.weightInput && weightDisplay) {
  if (setNativeValue(form.weightInput, weightDisplay) || setNativeValue(form.weightInput, String(weight))) {
    filled.push('weight');
  }
}
if (form.commentInput && comment) {
  if (setNativeValue(form.commentInput, comment)) filled.push('comment');
}
if (form.dateInput && (dateIso || dateSwiss)) {
  const isDateType = (form.dateInput.getAttribute('type') || '').toLowerCase() === 'date';
  if (setNativeValue(form.dateInput, isDateType ? dateIso : (dateSwiss || dateIso))) {
    filled.push('date');
  }
}
if (form.semesterInput && semester) {
  if (setNativeValue(form.semesterInput, semester)) filled.push('semester');
}

const formRoot = form.gradeInput.closest && (form.gradeInput.closest('form, mat-dialog-container, [role="dialog"], .modal, mat-card') || form.gradeInput.parentElement);
const buttons = queryAllDeep('button, input[type="submit"], [role="button"]', formRoot || document).filter((b) => isVisible(b) && !b.disabled);
const saveBtn = buttons.find((b) => {
  const t = norm([b.textContent, b.getAttribute('aria-label'), b.getAttribute('value')].join(' '));
  return (
    t.includes('speichern') ||
    t.includes('eintragen') ||
    t.includes('hinzufugen') ||
    t.includes('sichern') ||
    t.includes('save') ||
    t.includes('submit') ||
    (b.getAttribute('type') || '').toLowerCase() === 'submit'
  );
});

if (autoSubmit && saveBtn) {
  saveBtn.scrollIntoView({ behavior: 'smooth', block: 'center' });
  saveBtn.click();
  await wait(900);
  return { status: 'submitted', filledFields: filled };
}

if (saveBtn) {
  saveBtn.scrollIntoView({ behavior: 'smooth', block: 'center' });
  saveBtn.style.outline = '2px solid #4CD980';
}
return { status: 'filledNeedsSave', filledFields: filled };
''';
}
