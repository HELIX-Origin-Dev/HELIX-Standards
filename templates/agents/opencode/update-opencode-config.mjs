import fs from 'node:fs';
import path from 'node:path';

const DEFAULT_SCHEMA_URL = 'https://opencode.ai/config.json';

function stripJsonc(raw) {
  let out = '';
  let inString = false;
  let escaped = false;
  let inLineComment = false;
  let inBlockComment = false;

  for (let i = 0; i < raw.length; i += 1) {
    const ch = raw[i];
    const next = raw[i + 1];

    if (inLineComment) {
      if (ch === '\n') {
        inLineComment = false;
        out += ch;
      }
      continue;
    }

    if (inBlockComment) {
      if (ch === '*' && next === '/') {
        inBlockComment = false;
        i += 1;
      } else if (ch === '\n') {
        out += ch;
      }
      continue;
    }

    if (inString) {
      out += ch;
      if (escaped) {
        escaped = false;
      } else if (ch === '\\') {
        escaped = true;
      } else if (ch === '"') {
        inString = false;
      }
      continue;
    }

    if (ch === '"') {
      inString = true;
      out += ch;
      continue;
    }

    if (ch === '/' && next === '/') {
      inLineComment = true;
      i += 1;
      continue;
    }

    if (ch === '/' && next === '*') {
      inBlockComment = true;
      i += 1;
      continue;
    }

    out += ch;
  }

  // Remove trailing commas outside strings before } or ].
  let cleaned = '';
  inString = false;
  escaped = false;
  for (let i = 0; i < out.length; i += 1) {
    const ch = out[i];
    if (inString) {
      cleaned += ch;
      if (escaped) escaped = false;
      else if (ch === '\\') escaped = true;
      else if (ch === '"') inString = false;
      continue;
    }
    if (ch === '"') {
      inString = true;
      cleaned += ch;
      continue;
    }
    if (ch === ',') {
      let j = i + 1;
      while (j < out.length && /\s/.test(out[j])) j += 1;
      if (out[j] === '}' || out[j] === ']') continue;
    }
    cleaned += ch;
  }

  return cleaned;
}

function normalizeComparisonPath(value) {
  return String(value).replace(/\\/g, '/').replace(/\/+$/, '');
}

function parseArgs(argv) {
  const opts = {
    configPath: '',
    schemaUrl: DEFAULT_SCHEMA_URL,
    instructions: [],
    skills: [],
    allowSkills: [],
    readAllows: [],
    includeDefaultPermissions: false,
    dryRun: false,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    switch (arg) {
      case '--config':
        opts.configPath = argv[++i] ?? '';
        break;
      case '--schema':
        opts.schemaUrl = argv[++i] ?? DEFAULT_SCHEMA_URL;
        break;
      case '--instructions':
        opts.instructions.push(argv[++i] ?? '');
        break;
      case '--skills':
        opts.skills.push(argv[++i] ?? '');
        break;
      case '--allow-skill':
        opts.allowSkills.push(argv[++i] ?? '');
        break;
      case '--read-allow':
        opts.readAllows.push(argv[++i] ?? '');
        break;
      case '--include-default-permissions':
        opts.includeDefaultPermissions = true;
        break;
      case '--dry-run':
        opts.dryRun = true;
        break;
      default:
        throw new Error(`Unknown option: ${arg}`);
    }
  }

  if (!opts.configPath) {
    throw new Error('Missing required --config <path> option.');
  }
  return opts;
}

function buildDesiredPermissions(opts) {
  const rules = [];
  for (const pattern of opts.readAllows.filter(Boolean)) {
    rules.push({ action: 'read', resource: pattern, effect: 'allow' });
  }
  for (const skillId of opts.allowSkills.filter(Boolean)) {
    rules.push({ action: 'skill', resource: skillId, effect: 'allow' });
  }
  if (opts.includeDefaultPermissions) {
    rules.push(
      { action: 'read', resource: '*.env', effect: 'deny' },
      { action: 'read', resource: '*.env.*', effect: 'deny' },
      { action: 'read', resource: '*.env.example', effect: 'allow' },
      { action: 'read', resource: '*.pfx', effect: 'deny' },
      { action: 'shell', resource: 'git status*', effect: 'allow' },
      { action: 'shell', resource: 'git diff*', effect: 'allow' },
      { action: 'shell', resource: 'git log*', effect: 'allow' },
      { action: 'shell', resource: 'git add*', effect: 'ask' },
      { action: 'shell', resource: 'git commit*', effect: 'ask' },
      { action: 'shell', resource: 'git push*', effect: 'ask' },
      { action: 'shell', resource: 'git tag*', effect: 'ask' },
      { action: 'shell', resource: 'git reset*', effect: 'ask' },
      { action: 'shell', resource: 'git checkout*', effect: 'ask' },
      { action: 'shell', resource: 'git clean*', effect: 'ask' },
    );
  }
  return rules;
}

function mergeArrayPaths(existing, additions) {
  const result = Array.isArray(existing) ? existing.slice() : [];
  const seen = new Set(result.map((v) => normalizeComparisonPath(v)));
  const added = [];
  for (const item of additions.filter(Boolean)) {
    const key = normalizeComparisonPath(item);
    if (!seen.has(key)) {
      result.push(item);
      seen.add(key);
      added.push(item);
    }
  }
  return { result, added };
}

function backupTimestamp() {
  const d = new Date();
  const pad = (n) => String(n).padStart(2, '0');
  return `${d.getUTCFullYear()}${pad(d.getUTCMonth() + 1)}${pad(d.getUTCDate())}${pad(d.getUTCHours())}${pad(d.getUTCMinutes())}${pad(d.getUTCSeconds())}`;
}

function main() {
  const opts = parseArgs(process.argv.slice(2));
  const existed = fs.existsSync(opts.configPath);
  let config = {};

  if (existed) {
    const raw = fs.readFileSync(opts.configPath, 'utf8').replace(/^\uFEFF/, '');
    if (raw.trim().length > 0) {
      config = JSON.parse(stripJsonc(raw));
      if (config === null || typeof config !== 'object' || Array.isArray(config)) {
        throw new Error(`Expected JSON object in ${opts.configPath}`);
      }
    }
  }

  const changes = [];
  if (!config.$schema) {
    config.$schema = opts.schemaUrl;
    changes.push(`$schema -> ${opts.schemaUrl}`);
  }

  if (opts.instructions.length > 0) {
    const merged = mergeArrayPaths(config.instructions, opts.instructions);
    config.instructions = merged.result;
    if (merged.added.length > 0) {
      changes.push(`instructions +${merged.added.length} (${merged.added.join(', ')})`);
    }
  }

  if (opts.skills.length > 0 || (config.skills && !Array.isArray(config.skills) && typeof config.skills === 'object')) {
    let currentSkills = [];
    if (Array.isArray(config.skills)) {
      currentSkills = config.skills;
    } else if (config.skills && typeof config.skills === 'object') {
      const legacyPaths = Array.isArray(config.skills.paths) ? config.skills.paths : [];
      const legacyUrls = Array.isArray(config.skills.urls) ? config.skills.urls : [];
      currentSkills = [...legacyPaths, ...legacyUrls];
      changes.push('migrated deprecated skills.{paths,urls} object to v2 skills[] array');
    }
    const merged = mergeArrayPaths(currentSkills, opts.skills);
    config.skills = merged.result;
    if (merged.added.length > 0) {
      changes.push(`skills +${merged.added.length} (${merged.added.join(', ')})`);
    }
  }

  const desiredPermissions = buildDesiredPermissions(opts);
  if (desiredPermissions.length > 0) {
    if (config.permission && typeof config.permission === 'object') {
      console.log('[NOTE] Found legacy singular "permission" key; OpenCode v2 uses the ordered "permissions" array. Existing legacy key was left untouched.');
    }
    const existingRules = Array.isArray(config.permissions) ? config.permissions.slice() : [];
    const seenRules = new Set(
      existingRules
        .filter((r) => r && typeof r === 'object')
        .map((r) => `${r.action}::${normalizeComparisonPath(r.resource)}`),
    );
    const addedRules = [];
    for (const rule of desiredPermissions) {
      const key = `${rule.action}::${normalizeComparisonPath(rule.resource)}`;
      if (!seenRules.has(key)) {
        existingRules.push(rule);
        seenRules.add(key);
        addedRules.push(`${rule.effect}:${rule.action}(${rule.resource})`);
      }
    }
    if (!Array.isArray(config.permissions) || addedRules.length > 0) {
      config.permissions = existingRules;
      if (addedRules.length > 0) {
        changes.push(`permissions +${addedRules.length} (${addedRules.join(', ')})`);
      }
    }
  }

  if (existed && changes.length === 0) {
    console.log(`[OK] OpenCode v2 config already up to date: ${opts.configPath}`);
    return;
  }

  const output = `${JSON.stringify(config, null, 2)}\n`;
  if (opts.dryRun) {
    console.log(`[dry-run] ${existed ? 'update' : 'create'} ${opts.configPath}: ${changes.join('; ')}`);
    return;
  }

  fs.mkdirSync(path.dirname(opts.configPath), { recursive: true });
  if (existed) {
    const backupPath = `${opts.configPath}.bak-${backupTimestamp()}`;
    fs.copyFileSync(opts.configPath, backupPath);
    console.log(`[OK] backup ${opts.configPath} -> ${backupPath}`);
  }
  fs.writeFileSync(opts.configPath, output, 'utf8');
  console.log(`[OK] ${existed ? 'updated' : 'created'} ${opts.configPath}: ${changes.join('; ')}`);
}

main();
