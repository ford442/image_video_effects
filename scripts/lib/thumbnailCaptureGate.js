/**
 * The hard pixel check every captured PNG passes before it is written: black, magenta (the NaN /
 * error colour), flat, or transparent frames become a failure with a reason, never a file.
 *
 * Colour checks are scripts/lib/thumbnailFrameAnalysis.js (shared with the integrity audit and the
 * in-app scanner; the three move together). Transparency is checked here only: the app's thumbnail
 * readback forces alpha to 255 (src/gpuChores/pngEncode.ts), so it can only show up from another
 * writer (the minimal engine writes the shader's own alpha), and the audit/scanner thresholds stay
 * untouched.
 */
const frameAnalysis = require('./thumbnailFrameAnalysis');

/** Fraction of pixels that must be visible (alpha above MIN_ALPHA); mirrors the black check's 2%. */
const MIN_VISIBLE_RATIO = 0.02;
const MIN_ALPHA = 0.05;

function alphaStats(data, pixels) {
  let visible = 0;
  let sum = 0;
  for (let i = 3; i < pixels * 4; i += 4) {
    const a = data[i] / 255;
    sum += a;
    if (a > MIN_ALPHA) visible++;
  }
  return { visiblePixelRatio: pixels ? visible / pixels : 0, meanAlpha: pixels ? sum / pixels : 0 };
}

const isTransparentFrame = stats => stats.visiblePixelRatio != null && stats.visiblePixelRatio < MIN_VISIBLE_RATIO;

/** Stats of a decoded RGBA buffer: the colour stats plus alpha. */
function analyzeCapture(data, width, height) {
  return { ...frameAnalysis.analyzeRgbaBuffer(data, width, height), ...alphaStats(data, width * height) };
}

/** Failure reason for stats, or null. Transparent first: a transparent frame also reads black. */
function classifyCapture(stats) {
  if (isTransparentFrame(stats)) return 'transparent_frame';
  return frameAnalysis.classifyErrorFrame(stats);
}

function formatCaptureStats(stats) {
  const base = frameAnalysis.formatFrameStats(stats);
  return stats.visiblePixelRatio != null ? `${base} visiblePixelRatio=${stats.visiblePixelRatio.toFixed(4)}` : base;
}

/** Decode the PNG that would be committed and judge it. */
async function checkCapturedPng(png) {
  const sharp = require('sharp');
  const { data, info } = await sharp(png).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  const stats = analyzeCapture(data, info.width, info.height);
  const reason = classifyCapture(stats);
  return { ok: reason === null, reason, detail: formatCaptureStats(stats), stats };
}

module.exports = { MIN_VISIBLE_RATIO, MIN_ALPHA, alphaStats, isTransparentFrame, analyzeCapture, classifyCapture, formatCaptureStats, checkCapturedPng };
