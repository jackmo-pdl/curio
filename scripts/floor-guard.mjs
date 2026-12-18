#!/usr/bin/env node
// floor-guard.mjs — diff-scoped enforcement of the CONSTRAINTS.md floor (Swift + cross-stack).
// Usage: node scripts/floor-guard.mjs [--base <ref>]   (default base: HEAD)
import { execFileSync } from 'node:child_process';

const base = (() => {
  const i = process.argv.indexOf('--base');
  return i > -1 ? process.argv[i + 1] : 'HEAD';
})();

const git = (args, { diffExit = false } = {}) => {
  try {
    return execFileSync('git', args, {
      encoding: 'utf8',
      maxBuffer: 64 * 1024 * 1024,
      stdio: ['ignore', 'pipe', 'pipe']
    });
  } catch (e) {
    return diffExit && e.status === 1 && typeof e.stdout === 'string' ? e.stdout : null;
  }
};
const bail = (msg) => { console.error('floor-guard: ' + msg); process.exit(2); };

const top = git(['rev-parse', '--show-toplevel'])?.trim();
if (!top) bail('not inside a git work tree');
process.chdir(top);

const mergeBase = git(['merge-base', base, 'HEAD'])?.trim();
if (!mergeBase) bail('no merge base against ' + base);

const tracked = git(['diff', '--unified=0', mergeBase, '--']);
if (tracked === null) bail('could not diff against ' + mergeBase);
const untrackedFiles = git(['ls-files', '--others', '--exclude-standard']);
if (untrackedFiles === null) bail('could not list untracked files');
const TEXT_EXT = /\.(swift|yml|yaml|json|md|sh|mjs|js|ts|py|plist|entitlements|xcprivacy)$/i;
const SKIP_DIR = /^(logos|marketing|AppStoreConnectScreenshots|fastlane\/screenshots|App Review Edits|dist|website|figma-site|skills|data|\.)\//;
const untracked = untrackedFiles
  .split('\n')
  .filter((f) => Boolean(f) && TEXT_EXT.test(f) && !SKIP_DIR.test(f))
  .map((f) => {
    const d = git(['diff', '--no-index', '--unified=0', '/dev/null', f], { diffExit: true });
    if (d === null) bail('could not diff untracked file ' + f);
    return d;
  })
  .join('\n');
const diff = tracked + '\n' + untracked;

const added = [], removed = [], deleted = [], hunks = [];
const pathOf = (s) => s.replace(/^[ab]\//, '');
let file = '', oldFile = '', inHeader = false, currentHunk = null;
for (const line of diff.split('\n')) {
  if (line.startsWith('diff ')) { inHeader = true; currentHunk = null; }
  else if (line.startsWith('@@')) {
    inHeader = false;
    currentHunk = { file, header: line, added: [], removed: [] };
    hunks.push(currentHunk);
  }
  else if (inHeader) {
    if (line.startsWith('--- ')) oldFile = pathOf(line.slice(4));
    else if (line.startsWith('+++ ')) {
      const newFile = pathOf(line.slice(4));
      file = newFile === '/dev/null' ? oldFile : newFile;
      if (newFile === '/dev/null') deleted.push(file);
    }
  }
  else if (line.startsWith('+')) {
    const entry = { file, text: line.slice(1) };
    added.push(entry);
    if (currentHunk) currentHunk.added.push(entry.text);
  }
  else if (line.startsWith('-')) {
    const entry = { file, text: line.slice(1) };
    removed.push(entry);
    if (currentHunk) currentHunk.removed.push(entry.text);
  }
}

const findings = [];
const flag = (rule, f, detail) => findings.push({ rule, file: f, text: detail.trim().slice(0, 120) });
const isTest = (f) => /Tests\.swift$|\.(test|spec)\.|_test\.|test_/.test(f);
const isConstraints = (f) => /(^|\/)CONSTRAINTS\.md$/.test(f);
const isSelfOrPlanningDoc = (f) => /^(CONSTRAINTS\.md|AGENTS\.md|CLAUDE\.md|tasks\/|scripts\/floor-guard\.mjs$|scripts\/check_constraints\.sh$)/.test(f);

// Swift + general suppressions, stubs, skips, and redacted secrets
const SUPPRESSIONS = /swiftlint:disable|@ts-ignore|@ts-nocheck|eslint-disable|biome-ignore|# *noqa|# *type: *ignore|istanbul ignore|nosemgrep|gitleaks:allow|Stryker disable/;
const STUBS = /fatalError\(\s*"([^"]*(?:TODO|Not implemented|unimplemented)[^"]*)"\s*\)|throw new (Error|NotImplemented).*[Nn]ot implemented|\bcatch\s*\{\s*\}|\/\/\s*TODO\b/;
const SKIPS = /@Test\([^)]*\.disabled|\bXCTSkip\(|\.(skip|todo)\b|\bxit\(|\bxdescribe\(/;
const SECRET_PATTERNS = /(?:sk_live_(?!Example|Test|Fake)[0-9a-zA-Z]{16,}|ghp_(?!Example|Test|Fake)[0-9a-zA-Z]{20,}|AIza(?!Example|Test|Fake)[0-9A-Za-z\-_]{32,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)/;

for (const { file, text } of added) {
  if (SECRET_PATTERNS.test(text) && !isSelfOrPlanningDoc(file)) {
    // Redact: never print matched secret value!
    flag('hardcoded-secret', file, '[REDACTED SECRET PATTERN MATCH]');
  }
  if (!isSelfOrPlanningDoc(file)) {
    if (SUPPRESSIONS.test(text)) flag('silenced-checker', file, text);
    if (STUBS.test(text)) flag('unfinished-work', file, text);
    if (SKIPS.test(text)) flag('test-made-easier', file, text);
  }
  if (isConstraints(file) && /^\| *(W|E)\d+ *\|/.test(text)) flag('new-exception', file, text);
}

const ASSERTION_RE = /(#expect\(|#require\(|XCTAssert|\bexpect\(|\bassert\b)/;
for (const f of deleted) if (isTest(f)) flag('test-deleted', f, 'file deleted');
for (const h of hunks) {
  if (!isTest(h.file) || deleted.includes(h.file)) continue;
  const remAsserts = h.removed.filter((t) => ASSERTION_RE.test(t));
  if (remAsserts.length === 0) continue;
  const addAsserts = h.added.filter((t) => ASSERTION_RE.test(t));
  if (addAsserts.length < remAsserts.length) {
    for (const text of remAsserts.slice(addAsserts.length)) {
      flag('assertion-removed', h.file, text);
    }
  }
}

const ruleKey = (t) => {
  const s = t.trim();
  if (s.startsWith('|')) return s.split('|').map((c) => c.trim()).filter(Boolean)[0] ?? '';
  if (/^[-*] /.test(s)) return s.slice(2).split(':')[0].trim();
  return null;
};
const isException = (t) => /^\| *(W|E)\d+ *\|/.test(t.trim());
const MIN_BEFORE = /(>=|>|≥|at least|minimum|\bmin\b|no less than|not fall|not drop)\s*$/;
const MAX_BEFORE = /(<=|<|≤|at most|maximum|\bmax\b|no more than|under|below|not grow|not exceed)\s*$/;
const MIN_AFTER = /^\s*\S*\s*(?:\|\s*)?(or more|or higher|must not fall|must not drop)/;
const MAX_AFTER = /^\s*\S*\s*(?:\|\s*)?(or less|or lower|must not grow|must not exceed)/;
const thresholds = (t) => {
  const out = [], re = /\d+(?:\.\d+)?/g;
  let m;
  while ((m = re.exec(t))) {
    const before = t.slice(Math.max(0, m.index - 24), m.index).toLowerCase();
    const after = t.slice(m.index + m[0].length, m.index + m[0].length + 40).toLowerCase();
    const dir = MIN_BEFORE.test(before) || MIN_AFTER.test(after) ? 'min'
      : MAX_BEFORE.test(before) || MAX_AFTER.test(after) ? 'max' : null;
    out.push({ n: Number(m[0]), dir });
  }
  return out;
};

const removedRules = removed.filter((l) => isConstraints(l.file) && ruleKey(l.text) !== null);
const addedRules = added.filter((l) => isConstraints(l.file) && ruleKey(l.text) !== null);
for (const r of removedRules) {
  const a = addedRules.find((x) => ruleKey(x.text) === ruleKey(r.text));
  if (!a) {
    if (!isException(r.text)) flag('rule-removed', r.file, r.text);
    continue;
  }
  const before = thresholds(r.text), after = thresholds(a.text);
  let verdict = null;
  for (const dir of ['min', 'max', null]) {
    const was = before.filter((x) => x.dir === dir), now = after.filter((x) => x.dir === dir);
    was.forEach((b, i) => {
      const n = now[i];
      if (verdict) return;
      if (!n) verdict = 'threshold-removed';
      else if (n.n === b.n) return;
      else if (dir === 'min' ? n.n < b.n : dir === 'max' ? n.n > b.n : true) {
        verdict = dir ? 'threshold-loosened' : 'threshold-changed';
      }
    });
  }
  if (verdict) flag(verdict, r.file, r.text + '  ->  ' + a.text);
}

if (findings.length === 0) { console.log('floor-guard: clean'); process.exit(0); }
console.error('floor-guard: ' + findings.length + ' floor violation(s):');
for (const f of findings) console.error(`  [${f.rule}] ${f.file}: ${f.text}`);
process.exit(1);
