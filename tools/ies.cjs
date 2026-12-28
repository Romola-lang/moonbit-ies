#!/usr/bin/env node
"use strict";

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const { TextDecoder } = require("node:util");

const HELP_TEXT = `moonbit-ies CLI (Pure MoonBit ANSI/IESNA LM-63 & EULUMDAT Photometric Engine)

Usage:
  node tools/ies.cjs --help
  node tools/ies.cjs inspect [--format <auto|ies|ldt>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/ies.cjs convert --to <ies|ldt> [--format <auto|ies|ldt>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/ies.cjs flux [--format <auto|ies|ldt>] [--tilt <deg>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/ies.cjs lut [--format <auto|ies|ldt>] [--width <w>] [--height <h>] [--raw] [--tilt <deg>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/ies.cjs illuminance [--format <auto|ies|ldt>] [--x-min <m>] [--x-max <m>] [--y-min <m>] [--y-max <m>] [--z-plane <m>] [--mount-z <m>] [--nx <n>] [--ny <n>] [--cols <n>] [--rows <n>] [--mf <f>] [--yaw <deg>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/ies.cjs audit [--format <auto|ies|ldt>] [--min-lor <pct>] [--max-lor <pct>] [--min-efficacy <lm/W>] [--max-closure <rel>] [--max-ldt-drift <pct>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/ies.cjs diff [--max-rel-diff <rel>] [--max-flux-diff <rel>] [--out <file> [--exclusive]] <fileA> <fileB>
  node tools/ies.cjs render-svg [--mode <polar|isolux>] [--format <auto|ies|ldt>] [--title <text>] [--mount-z <m>] [--cols <n>] [--rows <n>] [--out <file> [--exclusive]] <input | --stdin | ->
  node tools/ies.cjs render-html [--format <auto|ies|ldt>] [--title <text>] [--mount-z <m>] [--no-grid] [--out <file> [--exclusive]] <input | --stdin | ->

Options:
  --stdin              Read photometric text strictly as UTF-8 or UTF-16 LE/BE BOM from stdin (equivalent to '-')
  --format <fmt>       Input format hint: auto (default), ies, or ldt
  --to <fmt>           Target format for convert: ies or ldt
  --out <file>         Write primary output to <file> (converted file / SVG / HTML / JSON)
  --exclusive          Publish --out atomically via temp file + fsync + hard-link; fail if target exists

JSON Schema:
  All JSON responses include "schema": "moonbit.ies.v1".

Exit codes:
  0  Success / valid / audit certified / diff within tolerance
  2  Usage, file I/O, invalid UTF-8, exclusive output collision, or malformed .ies/.ldt input
  3  Audit certification failed OR diff exceeded tolerance gate
`;

function loadCore() {
  const root = path.resolve(__dirname, "..");
  const candidates = [
    path.join(root, "_build", "js", "release", "build", "js", "js.js"),
    path.join(root, "_build", "js", "debug", "build", "js", "js.js"),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return require(p);
    }
  }
  console.error(
    "Compiled MoonBit JS bundle not found. Run: moon build --target js --release"
  );
  process.exit(2);
}

function decodeStrictUtf8(buf, label) {
  if (buf.length === 0) {
    console.error(`Empty input from ${label}`);
    process.exit(2);
  }
  // Support UTF-16 LE BOM (FF FE) and UTF-16 BE BOM (FE FF) fail-closed
  if (
    (buf.length >= 2 && buf[0] === 0xff && buf[1] === 0xfe) ||
    (buf.length >= 2 && buf[0] === 0xfe && buf[1] === 0xff)
  ) {
    const isLe = buf[0] === 0xff;
    const payload = buf.subarray(2);
    if (payload.length % 2 !== 0) {
      console.error(`Truncated UTF-16 byte stream in ${label} (odd length)`);
      process.exit(2);
    }
    const decoder = new TextDecoder(isLe ? "utf-16le" : "utf-16be", {
      fatal: true,
      ignoreBOM: true,
    });
    try {
      return decoder.decode(payload);
    } catch (err) {
      console.error(`Invalid UTF-16 byte sequence in ${label}: ${err.message}`);
      process.exit(2);
    }
  }
  const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: false });
  try {
    return decoder.decode(buf);
  } catch (err) {
    console.error(`Invalid UTF-8 byte sequence in ${label}: ${err.message}`);
    process.exit(2);
  }
}

function readTextInput(argPath) {
  let raw;
  const isStdin = argPath === "-" || argPath === "--stdin";
  if (isStdin) {
    try {
      raw = fs.readFileSync(0);
    } catch (err) {
      console.error(`Failed to read stdin: ${err.message}`);
      process.exit(2);
    }
    return decodeStrictUtf8(raw, "stdin");
  }
  try {
    raw = fs.readFileSync(argPath);
  } catch (err) {
    console.error(`Failed to read file '${argPath}': ${err.message}`);
    process.exit(2);
  }
  return decodeStrictUtf8(raw, `'${argPath}'`);
}

function writeFileOutput(destPath, content, exclusive) {
  const resolved = path.resolve(destPath);
  const parent = path.dirname(resolved);
  const buf = Buffer.isBuffer(content) ? content : Buffer.from(content, "utf8");
  if (!exclusive) {
    try {
      fs.writeFileSync(resolved, buf);
      return;
    } catch (err) {
      console.error(`Failed to write '${destPath}': ${err.message}`);
      process.exit(2);
    }
  }
  const tmpName = `.ies-tmp-${process.pid}-${crypto.randomBytes(6).toString("hex")}`;
  const tmpPath = path.join(parent, tmpName);
  let fd = null;
  let linked = false;
  try {
    fd = fs.openSync(tmpPath, "wx", 0o644);
    fs.writeFileSync(fd, buf);
    fs.fsyncSync(fd);
    fs.closeSync(fd);
    fd = null;
    fs.linkSync(tmpPath, resolved);
    linked = true;
  } catch (err) {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch (_) {}
    }
    try {
      if (fs.existsSync(tmpPath)) {
        fs.unlinkSync(tmpPath);
      }
    } catch (_) {}
    console.error(`Failed exclusive publish to '${destPath}': ${err.message}`);
    process.exit(2);
  }
  try {
    fs.unlinkSync(tmpPath);
  } catch (err) {
    console.error(
      `Published '${destPath}' but failed cleaning temp '${tmpPath}': ${err.message}`
    );
    process.exit(2);
  }
  if (!linked) {
    process.exit(2);
  }
}

function writeStdoutAndExit(text, exitCode) {
  process.stdout.on("error", (err) => {
    console.error(`stdout: ${err.message}`);
    process.exit(2);
  });
  process.stdout.write(text, () => {
    process.exit(exitCode);
  });
}

function parseIntOpt(name, raw) {
  if (!/^-?\d+$/.test(raw)) {
    console.error(`${name} must be an integer, got '${raw}'`);
    process.exit(2);
  }
  const n = Number(raw);
  if (!Number.isSafeInteger(n)) {
    console.error(`${name} out of range: '${raw}'`);
    process.exit(2);
  }
  return n;
}

function parseFloatOpt(name, raw) {
  if (raw === "" || !Number.isFinite(Number(raw))) {
    console.error(`${name} must be a finite number, got '${raw}'`);
    process.exit(2);
  }
  return Number(raw);
}

function parseArgs(argv) {
  const opts = {
    stdin: false,
    format: "auto",
    to: null,
    out: null,
    exclusive: false,
    tilt: 0.0,
    minLor: 1.0,
    maxLor: 105.0,
    minEfficacy: 0.0,
    maxClosure: 0.01,
    maxLdtDrift: 2.0,
    maxRelDiff: 0.01,
    maxFluxDiff: 0.01,
    mode: "polar",
    title: "",
    xMin: 0.0,
    xMax: 6.0,
    yMin: 0.0,
    yMax: 6.0,
    zPlane: 0.75,
    mountZ: 3.0,
    nx: 9,
    ny: 9,
    cols: 1,
    rows: 1,
    lutWidth: 36,
    lutHeight: 19,
    rawLut: false,
    mf: 0.85,
    yaw: 0.0,
    noGrid: false,
    positional: [],
  };
  let i = 0;
  function needVal(flag) {
    if (i + 1 >= argv.length) {
      console.error(`Missing value for ${flag}`);
      process.exit(2);
    }
    i += 1;
    return argv[i];
  }
  while (i < argv.length) {
    const a = argv[i];
    if (a === "--stdin") {
      opts.stdin = true;
    } else if (a === "--exclusive") {
      opts.exclusive = true;
    } else if (a === "--no-grid") {
      opts.noGrid = true;
    } else if (a === "--raw") {
      opts.rawLut = true;
    } else if (a === "--format") {
      opts.format = needVal(a);
    } else if (a === "--to") {
      opts.to = needVal(a);
    } else if (a === "--out") {
      opts.out = needVal(a);
    } else if (a === "--tilt") {
      opts.tilt = parseFloatOpt(a, needVal(a));
    } else if (a === "--width") {
      opts.lutWidth = parseIntOpt(a, needVal(a));
    } else if (a === "--height") {
      opts.lutHeight = parseIntOpt(a, needVal(a));
    } else if (a === "--cols") {
      opts.cols = parseIntOpt(a, needVal(a));
    } else if (a === "--rows") {
      opts.rows = parseIntOpt(a, needVal(a));
    } else if (a === "--min-lor") {
      opts.minLor = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-lor") {
      opts.maxLor = parseFloatOpt(a, needVal(a));
    } else if (a === "--min-efficacy") {
      opts.minEfficacy = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-closure") {
      opts.maxClosure = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-ldt-drift") {
      opts.maxLdtDrift = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-rel-diff") {
      opts.maxRelDiff = parseFloatOpt(a, needVal(a));
    } else if (a === "--max-flux-diff") {
      opts.maxFluxDiff = parseFloatOpt(a, needVal(a));
    } else if (a === "--mode") {
      opts.mode = needVal(a);
    } else if (a === "--title") {
      opts.title = needVal(a);
    } else if (a === "--x-min") {
      opts.xMin = parseFloatOpt(a, needVal(a));
    } else if (a === "--x-max") {
      opts.xMax = parseFloatOpt(a, needVal(a));
    } else if (a === "--y-min") {
      opts.yMin = parseFloatOpt(a, needVal(a));
    } else if (a === "--y-max") {
      opts.yMax = parseFloatOpt(a, needVal(a));
    } else if (a === "--z-plane") {
      opts.zPlane = parseFloatOpt(a, needVal(a));
    } else if (a === "--mount-z") {
      opts.mountZ = parseFloatOpt(a, needVal(a));
    } else if (a === "--nx") {
      opts.nx = parseIntOpt(a, needVal(a));
    } else if (a === "--ny") {
      opts.ny = parseIntOpt(a, needVal(a));
    } else if (a === "--mf") {
      opts.mf = parseFloatOpt(a, needVal(a));
    } else if (a === "--yaw") {
      opts.yaw = parseFloatOpt(a, needVal(a));
    } else if (a === "-") {
      opts.positional.push("-");
    } else if (a.startsWith("--")) {
      console.error(`Unknown option '${a}'`);
      process.exit(2);
    } else {
      opts.positional.push(a);
    }
    i += 1;
  }
  if (!["auto", "ies", "ldt"].includes(opts.format)) {
    console.error(`Invalid --format '${opts.format}' (expected auto, ies, or ldt)`);
    process.exit(2);
  }
  if (opts.exclusive && !opts.out) {
    console.error("--exclusive requires --out <file>");
    process.exit(2);
  }
  return opts;
}

function resolveSingleInput(opts) {
  if (opts.stdin && opts.positional.length > 0) {
    console.error("Cannot combine --stdin with a positional input path");
    process.exit(2);
  }
  if (opts.stdin) {
    return readTextInput("--stdin");
  }
  if (opts.positional.length !== 1) {
    console.error("Expected exactly one input file path (or --stdin / '-')");
    process.exit(2);
  }
  return readTextInput(opts.positional[0]);
}

function handleJsonEnvelope(rawJson, opts, customExitCodeFn) {
  let obj;
  try {
    obj = JSON.parse(rawJson);
  } catch (err) {
    console.error(`Internal JSON parse error: ${err.message}`);
    process.exit(2);
  }
  const formatted = JSON.stringify(obj, null, 2) + "\n";
  if (!obj.ok) {
    writeStdoutAndExit(formatted, 2);
    return;
  }
  const code = customExitCodeFn ? customExitCodeFn(obj) : 0;
  if (opts.out) {
    writeFileOutput(opts.out, formatted, opts.exclusive);
  }
  writeStdoutAndExit(formatted, code);
}

function main() {
  const argv = process.argv.slice(2);
  if (argv.length === 0 || argv.includes("--help") || argv.includes("-h")) {
    writeStdoutAndExit(HELP_TEXT, 0);
    return;
  }

  const cmd = argv[0];
  const opts = parseArgs(argv.slice(1));
  const core = loadCore();

  if (cmd === "inspect") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(core.inspect_json(text, opts.format), opts);
  } else if (cmd === "convert") {
    if (!opts.to || !["ies", "ldt"].includes(opts.to)) {
      console.error("convert requires --to <ies|ldt>");
      process.exit(2);
    }
    const text = resolveSingleInput(opts);
    const obj = JSON.parse(core.convert_json(text, opts.format, opts.to));
    if (!obj.ok) {
      writeStdoutAndExit(JSON.stringify(obj, null, 2) + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, obj.content, opts.exclusive);
      const summary = {
        ok: true,
        schema: obj.schema,
        source_format: obj.source_format,
        target_format: obj.target_format,
        source_lumens: obj.source_lumens,
        target_lumens: obj.target_lumens,
        flux_rel_diff: obj.flux_rel_diff,
        sha256_hex: obj.sha256_hex,
        output_path: opts.out,
        output_bytes: Buffer.byteLength(obj.content, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(obj.content, 0);
    }
  } else if (cmd === "flux") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(core.flux_json(text, opts.format, opts.tilt), opts);
  } else if (cmd === "lut") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(
      core.lut_json(
        text,
        opts.format,
        opts.lutWidth,
        opts.lutHeight,
        !opts.rawLut,
        opts.tilt
      ),
      opts
    );
  } else if (cmd === "illuminance") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(
      core.illuminance_array_json(
        text,
        opts.format,
        opts.xMin,
        opts.xMax,
        opts.yMin,
        opts.yMax,
        opts.zPlane,
        opts.mountZ,
        opts.nx,
        opts.ny,
        opts.cols,
        opts.rows,
        opts.mf,
        opts.yaw
      ),
      opts
    );
  } else if (cmd === "audit") {
    const text = resolveSingleInput(opts);
    handleJsonEnvelope(
      core.audit_json(
        text,
        opts.format,
        opts.minLor,
        opts.maxLor,
        opts.minEfficacy,
        opts.maxClosure,
        opts.maxLdtDrift
      ),
      opts,
      (obj) => (obj.audit && obj.audit.certified ? 0 : 3)
    );
  } else if (cmd === "diff") {
    if (opts.stdin || opts.positional.length !== 2) {
      console.error("diff requires exactly two file paths: <fileA> <fileB>");
      process.exit(2);
    }
    const textA = readTextInput(opts.positional[0]);
    const textB = readTextInput(opts.positional[1]);
    handleJsonEnvelope(
      core.diff_json(
        textA,
        "auto",
        textB,
        "auto",
        opts.maxRelDiff,
        opts.maxFluxDiff
      ),
      opts,
      (obj) => (obj.diff && obj.diff.within_tolerance ? 0 : 3)
    );
  } else if (cmd === "render-svg") {
    const text = resolveSingleInput(opts);
    let rendered;
    if (opts.mode === "polar") {
      rendered = core.render_svg_polar(text, opts.format, opts.title);
    } else if (opts.mode === "isolux") {
      rendered = core.render_svg_isolux_array(
        text,
        opts.format,
        opts.title,
        opts.xMin,
        opts.xMax,
        opts.yMin,
        opts.yMax,
        opts.zPlane,
        opts.mountZ,
        opts.nx,
        opts.ny,
        opts.cols,
        opts.rows,
        opts.mf,
        opts.yaw
      );
    } else {
      console.error(`Invalid --mode '${opts.mode}' (expected polar or isolux)`);
      process.exit(2);
    }
    if (rendered.startsWith("{")) {
      writeStdoutAndExit(rendered + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, rendered, opts.exclusive);
      const summary = {
        ok: true,
        schema: "moonbit.ies.v1",
        mode: opts.mode,
        output_path: opts.out,
        output_bytes: Buffer.byteLength(rendered, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(rendered, 0);
    }
  } else if (cmd === "render-html") {
    const text = resolveSingleInput(opts);
    const rendered = core.render_html_report(
      text,
      opts.format,
      opts.title,
      !opts.noGrid,
      opts.mountZ
    );
    if (rendered.startsWith("{")) {
      writeStdoutAndExit(rendered + "\n", 2);
      return;
    }
    if (opts.out) {
      writeFileOutput(opts.out, rendered, opts.exclusive);
      const summary = {
        ok: true,
        schema: "moonbit.ies.v1",
        output_path: opts.out,
        output_bytes: Buffer.byteLength(rendered, "utf8"),
      };
      writeStdoutAndExit(JSON.stringify(summary, null, 2) + "\n", 0);
    } else {
      writeStdoutAndExit(rendered, 0);
    }
  } else {
    console.error(`Unknown subcommand '${cmd}'. Run --help for usage.`);
    process.exit(2);
  }
}

main();
