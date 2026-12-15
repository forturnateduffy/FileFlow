// Generates FileFlow's locally authored demo assets, app icon and SVG icon set.
// Everything is produced deterministically from code; no third-party assets are used.
// Run with Node.js 18+: node scripts/generate-assets.mjs
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const rawDir = path.join(root, 'entry', 'src', 'main', 'resources', 'rawfile', 'demo');
const entryMedia = path.join(root, 'entry', 'src', 'main', 'resources', 'base', 'media');
const appMedia = path.join(root, 'AppScope', 'resources', 'base', 'media');
for (const dir of [rawDir, entryMedia, appMedia]) {
  fs.mkdirSync(dir, { recursive: true });
}

// ---------------------------------------------------------------------------
// PNG helpers
// ---------------------------------------------------------------------------
const crcTable = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table[n] = c >>> 0;
  }
  return table;
})();

function crc32(buffer) {
  let c = 0xffffffff;
  for (let i = 0; i < buffer.length; i++) {
    c = crcTable[(c ^ buffer[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const typeBuffer = Buffer.from(type, 'ascii');
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const crcBuffer = Buffer.alloc(4);
  crcBuffer.writeUInt32BE(crc32(Buffer.concat([typeBuffer, data])), 0);
  return Buffer.concat([length, typeBuffer, data, crcBuffer]);
}

function encodePng(width, height, rgba) {
  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
  const stride = width * 4;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (stride + 1)] = 0;
    rgba.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
  }
  const compressed = zlib.deflateSync(raw, { level: 9 });
  return Buffer.concat([
    signature,
    pngChunk('IHDR', ihdr),
    pngChunk('IDAT', compressed),
    pngChunk('IEND', Buffer.alloc(0))
  ]);
}

function writePng(file, width, height, rgba) {
  fs.writeFileSync(file, encodePng(width, height, rgba));
}

function setPixel(buffer, width, x, y, r, g, b, a = 255) {
  if (x < 0 || y < 0 || x >= width || y >= (buffer.length / 4 / width)) {
    return;
  }
  const index = (y * width + x) * 4;
  const alpha = a / 255;
  buffer[index] = Math.round(buffer[index] * (1 - alpha) + r * alpha);
  buffer[index + 1] = Math.round(buffer[index + 1] * (1 - alpha) + g * alpha);
  buffer[index + 2] = Math.round(buffer[index + 2] * (1 - alpha) + b * alpha);
  buffer[index + 3] = Math.max(buffer[index + 3], a);
}

function blendLayer(target, layer, width, height) {
  for (let i = 0; i < width * height * 4; i += 4) {
    const alpha = layer[i + 3] / 255;
    if (alpha <= 0) continue;
    const outAlpha = alpha + (target[i + 3] / 255) * (1 - alpha);
    if (outAlpha <= 0) continue;
    target[i] = Math.round((layer[i] * alpha + target[i] * (1 - alpha)) / outAlpha);
    target[i + 1] = Math.round((layer[i + 1] * alpha + target[i + 1] * (1 - alpha)) / outAlpha);
    target[i + 2] = Math.round((layer[i + 2] * alpha + target[i + 2] * (1 - alpha)) / outAlpha);
    target[i + 3] = Math.round(outAlpha * 255);
  }
}

function insideRoundedRect(x, y, rx, ry, rw, rh, radius) {
  const cx = Math.max(rx + radius, Math.min(x, rx + rw - radius));
  const cy = Math.max(ry + radius, Math.min(y, ry + rh - radius));
  return (x - cx) ** 2 + (y - cy) ** 2 <= radius ** 2;
}

function downsample(source, sourceWidth, sourceHeight, factor) {
  const width = sourceWidth / factor;
  const height = sourceHeight / factor;
  const out = Buffer.alloc(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      let r = 0, g = 0, b = 0, a = 0;
      for (let sy = 0; sy < factor; sy++) {
        for (let sx = 0; sx < factor; sx++) {
          const i = ((y * factor + sy) * sourceWidth + (x * factor + sx)) * 4;
          const alpha = source[i + 3] / 255;
          r += source[i] * alpha;
          g += source[i + 1] * alpha;
          b += source[i + 2] * alpha;
          a += alpha;
        }
      }
      const count = factor * factor;
      const o = (y * width + x) * 4;
      out[o + 3] = Math.round((a / count) * 255);
      if (a > 0) {
        out[o] = Math.round(r / a);
        out[o + 1] = Math.round(g / a);
        out[o + 2] = Math.round(b / a);
      }
    }
  }
  return { width, height, data: out };
}

// ---------------------------------------------------------------------------
// App icon (256x256)
// ---------------------------------------------------------------------------
function makeAppIcon() {
  const scale = 4;
  const size = 256 * scale;
  const canvas = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const u = x / size;
      const v = y / size;
      // Diagonal blue gradient.
      const t = Math.min(1, Math.max(0, (u * 0.55 + v * 0.65) * 1.05));
      const r = Math.round(37 + (56 - 37) * t);
      const g = Math.round(99 + (189 - 99) * t);
      const b = Math.round(235 + (248 - 235) * t);
      // Soft radial highlight in the upper-left.
      const highlight = Math.max(0, 1 - Math.hypot(u - 0.22, v - 0.18) / 0.7);
      const add = Math.round(highlight * 22);
      const index = (y * size + x) * 4;
      canvas[index] = Math.min(255, r + add);
      canvas[index + 1] = Math.min(255, g + add);
      canvas[index + 2] = Math.min(255, b + add);
      canvas[index + 3] = insideRoundedRect(x, y, 0, 0, size, size, 0.23 * size) ? 255 : 0;
    }
  }
  // Build the logo in a separate transparent layer, then blend.
  const layer = Buffer.alloc(size * size * 4);
  const S = size;
  const white = [255, 255, 255];
  const drawRounded = (rx, ry, rw, rh, radius, color, alpha = 255) => {
    for (let y = Math.floor(ry); y < Math.ceil(ry + rh); y++) {
      for (let x = Math.floor(rx); x < Math.ceil(rx + rw); x++) {
        if (insideRoundedRect(x + 0.5, y + 0.5, rx, ry, rw, rh, radius)) {
          setPixel(layer, S, x, y, color[0], color[1], color[2], alpha);
        }
      }
    }
  };
  // Folder tab and body.
  drawRounded(S * 0.24, S * 0.28, S * 0.25, S * 0.17, S * 0.04, white, 245);
  drawRounded(S * 0.24, S * 0.36, S * 0.52, S * 0.36, S * 0.055, white, 250);
  // A blue "flow" arrow inside the folder.
  const arrow = [37, 99, 235];
  for (let y = 0; y < S; y++) {
    for (let x = 0; x < S; x++) {
      const px = x / S;
      const py = y / S;
      const inArrow = ((px > 0.33 && px < 0.67 && py > 0.515 && py < 0.565) ||
        (px > 0.58 && px < 0.675 && Math.abs(py - 0.54) < (0.675 - px) * 0.8));
      if (inArrow) {
        setPixel(layer, S, x, y, arrow[0], arrow[1], arrow[2], 255);
      }
    }
  }
  // Smart sparkle at the top-right of the icon.
  for (let y = 0; y < S; y++) {
    for (let x = 0; x < S; x++) {
      const px = x / S;
      const py = y / S;
      const dx = Math.abs(px - 0.76);
      const dy = Math.abs(py - 0.25);
      if (dx + dy < 0.085 || Math.hypot(dx, dy) < 0.027) {
        setPixel(layer, S, x, y, 255, 255, 255, 240);
      }
      const dx2 = Math.abs(px - 0.86);
      const dy2 = Math.abs(py - 0.15);
      if (dx2 + dy2 < 0.04) {
        setPixel(layer, S, x, y, 255, 255, 255, 210);
      }
    }
  }
  blendLayer(canvas, layer, S, S);
  const small = downsample(canvas, S, S, scale);
  const output = encodePng(small.width, small.height, small.data);
  fs.writeFileSync(path.join(appMedia, 'app_icon.png'), output);
  // The entry module uses a separately named copy so the resource merger does
  // not report a duplicate app_icon definition with AppScope.
  fs.writeFileSync(path.join(entryMedia, 'entry_icon.png'), output);
}

// ---------------------------------------------------------------------------
// Demo image (640x400)
// ---------------------------------------------------------------------------
function makeDemoImage() {
  const width = 640;
  const height = 400;
  const data = Buffer.alloc(width * height * 4);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const u = x / width;
      const v = y / height;
      // Abstract blue landscape.
      const wave1 = 0.58 + 0.07 * Math.sin(u * Math.PI * 2.2 + 0.4);
      const wave2 = 0.72 + 0.05 * Math.sin(u * Math.PI * 3.1 + 1.7);
      let r = 17, g = 86, b = 190;
      if (v > wave1) {
        r = 37; g = 132; b = 224;
      }
      if (v > wave2) {
        r = 14; g = 66; b = 150;
      }
      // Sun/moon circle.
      const dist = Math.hypot(u - 0.76, v - 0.27);
      if (dist < 0.11) {
        const glow = Math.max(0, 1 - dist / 0.11);
        r = Math.min(255, r + Math.round(140 * glow));
        g = Math.min(255, g + Math.round(110 * glow));
        b = Math.min(255, b + Math.round(35 * glow));
      }
      // Stars.
      const hash = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
      const star = (hash - Math.floor(hash)) > 0.997 && v < 0.5;
      if (star) {
        r = 255; g = 255; b = 255;
      }
      const index = (y * width + x) * 4;
      data[index] = r;
      data[index + 1] = g;
      data[index + 2] = b;
      data[index + 3] = 255;
    }
  }
  fs.writeFileSync(path.join(rawDir, 'sample.png'), encodePng(width, height, data));
}

// ---------------------------------------------------------------------------
// Demo WAV (audio)
// ---------------------------------------------------------------------------
function makeWav() {
  const sampleRate = 22050;
  const duration = 2.4;
  const samples = Math.floor(sampleRate * duration);
  const data = Buffer.alloc(samples * 2);
  const notes = [523.25, 659.25, 783.99, 1046.50, 783.99, 659.25];
  for (let i = 0; i < samples; i++) {
    const t = i / sampleRate;
    const noteIndex = Math.floor(t / 0.4) % notes.length;
    const local = (t % 0.4) / 0.4;
    const envelope = Math.min(1, local * 18) * Math.max(0, 1 - local * 0.35) * Math.min(1, (1 - local) * 6);
    const wave = Math.sin(2 * Math.PI * notes[noteIndex] * t) * 0.55 +
      Math.sin(2 * Math.PI * notes[noteIndex] * 2 * t) * 0.12;
    const value = Math.max(-1, Math.min(1, wave * envelope));
    data.writeInt16LE(Math.round(value * 16000), i * 2);
  }
  const header = Buffer.alloc(44);
  header.write('RIFF', 0, 'ascii');
  header.writeUInt32LE(36 + data.length, 4);
  header.write('WAVE', 8, 'ascii');
  header.write('fmt ', 12, 'ascii');
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(sampleRate, 24);
  header.writeUInt32LE(sampleRate * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write('data', 36, 'ascii');
  header.writeUInt32LE(data.length, 40);
  fs.writeFileSync(path.join(rawDir, 'sample.wav'), Buffer.concat([header, data]));
}

// ---------------------------------------------------------------------------
// Demo ZIP (stored entries)
// ---------------------------------------------------------------------------
function makeZip(entries) {
  const localParts = [];
  const centralParts = [];
  let offset = 0;
  for (const entry of entries) {
    const nameBuffer = Buffer.from(entry.name, 'utf8');
    const content = Buffer.isBuffer(entry.content) ? entry.content : Buffer.from(entry.content, 'utf8');
    const crc = crc32(content);
    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4);
    local.writeUInt16LE(0x0800, 6); // UTF-8 flag
    local.writeUInt16LE(0, 8);
    local.writeUInt16LE(0, 10);
    local.writeUInt16LE(0, 12);
    local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(content.length, 18);
    local.writeUInt32LE(content.length, 22);
    local.writeUInt16LE(nameBuffer.length, 26);
    local.writeUInt16LE(0, 28);
    localParts.push(local, nameBuffer, content);

    const central = Buffer.alloc(46);
    central.writeUInt32LE(0x02014b50, 0);
    central.writeUInt16LE(20, 4);
    central.writeUInt16LE(20, 6);
    central.writeUInt16LE(0x0800, 8);
    central.writeUInt16LE(0, 10);
    central.writeUInt16LE(0, 12);
    central.writeUInt16LE(0, 14);
    central.writeUInt32LE(crc, 16);
    central.writeUInt32LE(content.length, 20);
    central.writeUInt32LE(content.length, 24);
    central.writeUInt16LE(nameBuffer.length, 28);
    central.writeUInt16LE(0, 30);
    central.writeUInt16LE(0, 32);
    central.writeUInt16LE(0, 34);
    central.writeUInt16LE(0, 36);
    central.writeUInt32LE(0, 38);
    central.writeUInt32LE(offset, 42);
    centralParts.push(central, nameBuffer);
    offset += local.length + nameBuffer.length + content.length;
  }
  const centralSize = centralParts.reduce((sum, part) => sum + part.length, 0);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0);
  end.writeUInt16LE(0, 4);
  end.writeUInt16LE(0, 6);
  end.writeUInt16LE(entries.length, 8);
  end.writeUInt16LE(entries.length, 10);
  end.writeUInt32LE(centralSize, 12);
  end.writeUInt32LE(offset, 16);
  end.writeUInt16LE(0, 20);
  return Buffer.concat([...localParts, ...centralParts, end]);
}

function makeDemoZip() {
  const content = makeZip([
    { name: '说明.txt', content: '这是 FileFlow 示例压缩包中的真实文本文件。\n' },
    { name: '数据/清单.json', content: JSON.stringify({ project: 'FileFlow', items: [1, 2, 3] }, null, 2) + '\n' }
  ]);
  fs.writeFileSync(path.join(rawDir, 'archive.zip'), content);
}

// ---------------------------------------------------------------------------
// Demo PDF
// ---------------------------------------------------------------------------
function makePdf() {
  const lines = [
    'BT /F1 26 Tf 72 760 Td (FileFlow Demo Document) Tj ET',
    'BT /F1 12 Tf 72 726 Td (This PDF was generated locally for the FileFlow demo.) Tj ET',
    'BT /F1 12 Tf 72 704 Td (Features: browse, search, organize, analyze storage.) Tj ET',
    'BT /F1 12 Tf 72 682 Td (Scope: app sandbox and user-authorized folders only.) Tj ET',
    'BT /F1 10 Tf 72 60 Td (FileFlow - Smart File Manager) Tj ET'
  ];
  const stream = lines.join('\n');
  const objects = [];
  objects.push('<< /Type /Catalog /Pages 2 0 R >>');
  objects.push('<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
  objects.push('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>');
  objects.push('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
  objects.push(`<< /Length ${Buffer.byteLength(stream, 'latin1')} >>\nstream\n${stream}\nendstream`);
  const header = '%PDF-1.4\n';
  let output = header;
  const offsets = [0];
  for (let i = 0; i < objects.length; i++) {
    offsets.push(Buffer.byteLength(output, 'latin1'));
    output += `${i + 1} 0 obj\n${objects[i]}\nendobj\n`;
  }
  const xrefOffset = Buffer.byteLength(output, 'latin1');
  output += `xref\n0 ${objects.length + 1}\n`;
  output += '0000000000 65535 f \n';
  for (let i = 1; i <= objects.length; i++) {
    output += offsets[i].toString().padStart(10, '0') + ' 00000 n \n';
  }
  output += `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xrefOffset}\n%%EOF\n`;
  fs.writeFileSync(path.join(rawDir, 'sample.pdf'), Buffer.from(output, 'latin1'));
}

// ---------------------------------------------------------------------------
// Text demo content
// ---------------------------------------------------------------------------
function makeTexts() {
  const guide = [
    '欢迎使用 FileFlow 智能文件管家',
    '================================',
    '',
    '1. FileFlow 管理的是“应用专属空间”（应用沙箱内的“我的文件”）以及你主动授权的其他文件夹。',
    '2. 在“文件”页可以新建、重命名、复制、移动、删除、分享和导入文件。',
    '3. 点击文件可预览；长按文件卡片或点击“更多”可收藏、复制、移动、删除。',
    '4. “搜索”页支持按文件名实时搜索，也支持按图片、视频、音频、文档、压缩包和其他分类浏览。',
    '5. “分析”页仅统计本应用可访问的空间；设备数据分区容量会单独标注，不会冒充整机存储。',
    '6. “助手”页保存最近访问、收藏和常用文件夹，并基于本地访问历史给出轻量建议。',
    '7. 所有“智能”能力均在设备本地完成，不上传文件，也不需要网络或账号。',
    '',
    '示例文件均为 FileFlow 演示用真实文件，可安全删除。',
    ''
  ].join('\n');
  fs.writeFileSync(path.join(rawDir, 'guide.txt'), guide, 'utf8');

  const plan = [
    '# FileFlow 示例项目计划',
    '',
    '## 目标',
    '- 用一套清晰、稳定的文件管理体验，帮助用户快速找到并整理文件。',
    '- 在 OpenHarmony 上使用 Stage 模型、ArkTS 和 ArkUI 实现。',
    '',
    '## 里程碑',
    '1. 真实文件浏览与文件操作',
    '2. 搜索、分类和自适应布局',
    '3. 智能存储分析与本地建议',
    '4. 真机验证与性能优化',
    '',
    '> 这份 Markdown 文件可用于验证文档分类与文本预览。',
    ''
  ].join('\n');
  fs.writeFileSync(path.join(rawDir, 'plan.md'), plan, 'utf8');

  const data = {
    project: 'FileFlow',
    version: '1.0.0',
    platform: 'OpenHarmony 5.0.0 (API 12)',
    categories: ['图片', '视频', '音频', '文档', '压缩包', '其他'],
    privacy: '所有智能分析均在本地完成',
    generatedForDemo: true
  };
  fs.writeFileSync(path.join(rawDir, 'data.json'), JSON.stringify(data, null, 2) + '\n', 'utf8');
}

// ---------------------------------------------------------------------------
// SVG icon set
// ---------------------------------------------------------------------------
const C = {
  primary: '#2563EB',
  folder: '#F59E0B',
  image: '#3B82F6',
  video: '#8B5CF6',
  audio: '#10B981',
  document: '#F59E0B',
  archive: '#06B6D4',
  other: '#64748B',
  gray: '#64748B',
  white: '#FFFFFF',
  star: '#F59E0B'
};

function svg(body, color, strokeWidth = 1.8, fill = 'none') {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="${fill}" stroke="${color}" stroke-width="${strokeWidth}" stroke-linecap="round" stroke-linejoin="round">${body}</svg>\n`;
}

const icons = {
  ic_home: svg('<path d="M3 10.6 12 3l9 7.6"/><path d="M5.2 9.2V20h5.1v-5.4h3.4V20h5.1V9.2"/>', C.primary),
  ic_files: svg('<path d="M3 7.2A2.2 2.2 0 0 1 5.2 5h3.6l2 2h8A2.2 2.2 0 0 1 21 9.2v7.6a2.2 2.2 0 0 1-2.2 2.2H5.2A2.2 2.2 0 0 1 3 16.8Z"/>', C.primary),
  ic_search: svg('<circle cx="10.8" cy="10.8" r="6.8"/><path d="m15.8 15.8 4.7 4.7"/>', C.primary),
  ic_analysis: svg('<path d="M4 20V10.5"/><path d="M10 20V4"/><path d="M16 20v-7"/><path d="M22 20H2"/>', C.primary),
  ic_assistant: svg('<path d="M11 3.5 12.8 9l5.5 1.8-5.5 1.8L11 18l-1.8-5.4-5.5-1.8L9.2 9Z"/><path d="m19 15 .8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8Z"/>', C.primary),
  ic_folder: svg('<path d="M3 7.2A2.2 2.2 0 0 1 5.2 5h3.6l2 2h8A2.2 2.2 0 0 1 21 9.2v7.6a2.2 2.2 0 0 1-2.2 2.2H5.2A2.2 2.2 0 0 1 3 16.8Z"/>', C.folder, 1.8),
  ic_image: svg('<rect x="3" y="5" width="18" height="14" rx="3"/><circle cx="8.3" cy="10" r="1.6"/><path d="m21 15.8-4.7-4.7-6.8 6.8"/>', C.image),
  ic_video: svg('<rect x="3" y="6" width="12.5" height="12" rx="2.5"/><path d="m15.5 10.2 5.5-2.7v9l-5.5-2.7"/>', C.video),
  ic_audio: svg('<path d="M9 17.5V5.4l10-2v11.9"/><ellipse cx="6.8" cy="17.5" rx="2.2" ry="1.8"/><ellipse cx="16.8" cy="15.3" rx="2.2" ry="1.8"/>', C.audio, 1.7),
  ic_document: svg('<path d="M6 3h7l5 5v13H6Z"/><path d="M13 3v5h5"/><path d="M9 12h6"/><path d="M9 15.5h6"/><path d="M9 19h4"/>', C.document),
  ic_archive: svg('<rect x="3" y="4" width="18" height="5" rx="1.2"/><path d="M5 9v10h14V9"/><path d="M10 4v5"/><path d="M14 4v5"/><path d="M10.3 12h3.4v3.2h-3.4Z"/>', C.archive),
  ic_other: svg('<path d="M6 3h8l4 4v14H6Z"/><path d="M14 3v4h4"/><circle cx="9.5" cy="12" r=".6" fill="currentColor"/><circle cx="12.5" cy="12" r=".6" fill="currentColor"/><circle cx="15.5" cy="12" r=".6" fill="currentColor"/>', C.other),
  ic_more: svg('<circle cx="12" cy="5" r="1.4" fill="currentColor"/><circle cx="12" cy="12" r="1.4" fill="currentColor"/><circle cx="12" cy="19" r="1.4" fill="currentColor"/>', C.gray, 1.2),
  ic_more_h: svg('<circle cx="5" cy="12" r="1.4" fill="currentColor"/><circle cx="12" cy="12" r="1.4" fill="currentColor"/><circle cx="19" cy="12" r="1.4" fill="currentColor"/>', C.gray, 1.2),
  ic_star: svg('<path d="m12 3 2.8 5.7 6.2.9-4.5 4.4 1.1 6.2L12 17.3 6.4 20.2l1.1-6.2L3 9.6l6.2-.9Z"/>', C.star),
  ic_star_filled: svg('<path d="m12 3 2.8 5.7 6.2.9-4.5 4.4 1.1 6.2L12 17.3 6.4 20.2l1.1-6.2L3 9.6l6.2-.9Z"/>', C.star, 1.5, C.star),
  ic_add: svg('<path d="M12 5v14"/><path d="M5 12h14"/>', C.primary, 2.2),
  ic_import: svg('<path d="M12 3v12"/><path d="m7.5 10.5 4.5 4.5 4.5-4.5"/><path d="M4 20h16"/>', C.primary, 2),
  ic_grid: svg('<rect x="3.5" y="3.5" width="6.5" height="6.5" rx="1.5"/><rect x="14" y="3.5" width="6.5" height="6.5" rx="1.5"/><rect x="3.5" y="14" width="6.5" height="6.5" rx="1.5"/><rect x="14" y="14" width="6.5" height="6.5" rx="1.5"/>', C.gray, 1.7),
  ic_list: svg('<path d="M8 6h12"/><path d="M8 12h12"/><path d="M8 18h12"/><circle cx="4" cy="6" r="1" fill="currentColor"/><circle cx="4" cy="12" r="1" fill="currentColor"/><circle cx="4" cy="18" r="1" fill="currentColor"/>', C.gray, 1.8),
  ic_sort: svg('<path d="M4 7h10"/><path d="M4 12h7"/><path d="M4 17h4"/><path d="M17 5v14"/><path d="m14 16 3 3 3-3"/>', C.gray, 1.8),
  ic_filter: svg('<path d="M3 5h18l-7 8v6l-4-2v-4Z"/>', C.gray, 1.8),
  ic_back: svg('<path d="m14.5 5-7 7 7 7"/>', C.primary, 2.1),
  ic_chevron_right: svg('<path d="m9 5 7 7-7 7"/>', C.gray, 1.9),
  ic_chevron_down: svg('<path d="m5 9 7 7 7-7"/>', C.gray, 1.9),
  ic_arrow_up: svg('<path d="m5 15 7-7 7 7"/>', C.primary, 2),
  ic_share: svg('<circle cx="18" cy="5" r="2.4"/><circle cx="6" cy="12" r="2.4"/><circle cx="18" cy="19" r="2.4"/><path d="m8.2 10.8 7.6-4.5"/><path d="m8.2 13.2 7.6 4.5"/>', C.primary, 1.8),
  ic_trash: svg('<path d="M4 7h16"/><path d="M9 7V4h6v3"/><path d="M6 7l1 13h10l1-13"/><path d="M10 11v5"/><path d="M14 11v5"/>', '#EF4444', 1.8),
  ic_edit: svg('<path d="M4 20h4l11-11a2.4 2.4 0 0 0-3.4-3.4L4.6 16.6Z"/><path d="m14.2 7.2 2.6 2.6"/>', C.primary, 1.8),
  ic_copy: svg('<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/>', C.primary, 1.8),
  ic_move: svg('<path d="M3 7.2A2.2 2.2 0 0 1 5.2 5h3.6l2 2h3.7"/><path d="M3 7.2v9.6A2.2 2.2 0 0 0 5.2 19H13"/><path d="M15 13h6"/><path d="m18 10 3 3-3 3"/>', C.primary, 1.8),
  ic_close: svg('<path d="m6 6 12 12"/><path d="m18 6-12 12"/>', C.gray, 2),
  ic_clock: svg('<circle cx="12" cy="12" r="8.5"/><path d="M12 7v5.3l3.4 2"/>', C.primary, 1.8),
  ic_folder_plus: svg('<path d="M3 7.2A2.2 2.2 0 0 1 5.2 5h3.6l2 2h8A2.2 2.2 0 0 1 21 9.2v7.6a2.2 2.2 0 0 1-2.2 2.2H5.2A2.2 2.2 0 0 1 3 16.8Z"/><path d="M12 11v5"/><path d="M9.5 13.5h5"/>', C.primary, 1.8),
  ic_refresh: svg('<path d="M20 11a8 8 0 1 0-2.3 5.7"/><path d="M20 4v7h-7"/>', C.primary, 1.8),
  ic_check: svg('<path d="m5 12.5 4.5 4.5L19 6.5"/>', C.primary, 2.2),
  ic_storage: svg('<ellipse cx="12" cy="5.5" rx="7.5" ry="3"/><path d="M4.5 5.5v6c0 1.7 3.4 3 7.5 3s7.5-1.3 7.5-3v-6"/><path d="M4.5 11.5v6c0 1.7 3.4 3 7.5 3s7.5-1.3 7.5-3v-6"/>', C.primary, 1.8),
  ic_info: svg('<circle cx="12" cy="12" r="9"/><path d="M12 11v6"/><circle cx="12" cy="7.7" r=".8" fill="currentColor"/>', C.gray, 1.7),
  ic_shield: svg('<path d="M12 3 19 6v5.5c0 4.4-2.8 7.7-7 9.5-4.2-1.8-7-5.1-7-9.5V6Z"/><path d="m8.8 12 2.2 2.2 4.2-4.4"/>', C.primary, 1.8),
  ic_arrow_down: svg('<path d="M12 4v15"/><path d="m6.5 13.5 5.5 5.5 5.5-5.5"/>', C.primary, 2),
  ic_arrow_right: svg('<path d="M4 12h15"/><path d="m13.5 6.5 5.5 5.5-5.5 5.5"/>', C.primary, 2),
  ic_broom: svg('<path d="m14 4 6 6"/><path d="M4 20c.5-4.4 2.4-7.2 6-8.4l5.8 5.8C14.6 21 11.6 22.5 4 20Z"/><path d="m10 11.6 3-3"/>', C.audio, 1.8),
  ic_add_white: svg('<path d="M12 5v14"/><path d="M5 12h14"/>', C.white, 2.3),
  ic_folder_white: svg('<path d="M3 7.2A2.2 2.2 0 0 1 5.2 5h3.6l2 2h8A2.2 2.2 0 0 1 21 9.2v7.6a2.2 2.2 0 0 1-2.2 2.2H5.2A2.2 2.2 0 0 1 3 16.8Z"/>', C.white, 1.8),
  ic_search_white: svg('<circle cx="10.8" cy="10.8" r="6.8"/><path d="m15.8 15.8 4.7 4.7"/>', C.white, 2)
};

function makeIcons() {
  for (const [name, content] of Object.entries(icons)) {
    fs.writeFileSync(path.join(entryMedia, `${name}.svg`), content);
  }
}

// ---------------------------------------------------------------------------
makeAppIcon();
makeDemoImage();
makeWav();
makeDemoZip();
makePdf();
makeTexts();
makeIcons();
console.log('Generated app icon, demo assets and SVG icons.');
