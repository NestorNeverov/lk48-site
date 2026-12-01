// Ролики из открытого зеркала публичных каналов (tg.i-c-a.su) — только после сверки с самим Telegram.
//
// Зачем: крупные ролики (больше ~15 МБ) Telegram на открытой странице канала не отдаёт («Media is too big»),
// а зеркало качает их через свою учётную запись Telegram. Нашему сайту и хостингу зеркало ничего прислать не может —
// его только читает сборщик на машине GitHub. Но чужой сервис теоретически может подсунуть не тот файл,
// поэтому ролик принимается, только если ВСЁ сходится с тем, что показывает сам Telegram:
//   1) обложка из зеркала совпадает байт в байт с обложкой, которую отдал Telegram (cdn telesco.pe);
//   2) ответ — именно MP4 (тип video/mp4 и сигнатура ftyp в начале файла), не больше предела по размеру;
//   3) длительность ролика (по заголовку MP4) совпадает с длительностью у Telegram (±2 с).
// Не сошлось хоть что-то — ролик не публикуется, на сайте остаётся ссылка на Telegram.
import fs from "node:fs";
import crypto from "node:crypto";

/** «1:57» или «1:02:03» → секунды. */
export function toSeconds(duration: string): number {
  return duration.split(":").reduce((total, part) => total * 60 + Number(part), 0);
}

/** Длительность MP4 по коробке moov/mvhd, в секундах; null — если заголовка нет или он испорчен. */
export function mp4Duration(buffer: Buffer): number | null {
  const walk = (start: number, end: number): number | null => {
    let pos = start;
    while (pos + 8 <= end) {
      let size = buffer.readUInt32BE(pos);
      const type = buffer.toString("latin1", pos + 4, pos + 8);
      let header = 8;
      if (size === 1) {
        if (pos + 16 > end) return null;
        size = Number(buffer.readBigUInt64BE(pos + 8));
        header = 16;
      } else if (size === 0) {
        size = end - pos;
      }
      if (size < header || pos + size > end) return null;
      if (type === "moov") return walk(pos + header, pos + size);
      if (type === "mvhd") {
        const version = buffer[pos + header];
        const body = pos + header + 4;
        if (version === 1) {
          const scale = buffer.readUInt32BE(body + 16);
          return scale ? Number(buffer.readBigUInt64BE(body + 20)) / scale : null;
        }
        const scale = buffer.readUInt32BE(body + 8);
        return scale ? buffer.readUInt32BE(body + 12) / scale : null;
      }
      pos += size;
    }
    return null;
  };
  return walk(0, buffer.length);
}

const sha256 = (data: Buffer) => crypto.createHash("sha256").update(data).digest("hex");

type Options = {
  mirror: string;        // https://tg.i-c-a.su
  channel: string;       // lippot
  msg: string;           // номер сообщения с роликом
  thumbFile: string;     // обложка этого ролика, скачанная у самого Telegram
  duration: string;      // длительность у Telegram, «1:57»
  maxBytes: number;
  log?: (line: string) => void;
};

/** Скачать ролик из зеркала и проверить. Возвращает содержимое файла или null (с причиной в журнале). */
export async function fetchVerifiedMirrorVideo(o: Options): Promise<Buffer | null> {
  const log = o.log ?? ((line: string) => console.log(line));
  const reject = (reason: string) => { log(`зеркало, сообщение ${o.msg}: ролик НЕ принят — ${reason}`); return null; };
  if (!/^\d+$/.test(o.msg) || !/^[A-Za-z0-9_]+$/.test(o.channel)) return reject("неверный номер или канал");
  if (!o.duration || !fs.existsSync(o.thumbFile)) return reject("нет обложки или длительности от Telegram для сверки");
  try {
    const base = `${o.mirror}/media/${o.channel}/${o.msg}`;
    const preview = await fetch(`${base}/preview`, { signal: AbortSignal.timeout(60_000), redirect: "error" });
    if (!preview.ok) return reject(`обложка: ответ ${preview.status}`);
    if (sha256(Buffer.from(await preview.arrayBuffer())) !== sha256(fs.readFileSync(o.thumbFile))) {
      return reject("обложка не совпадает с обложкой Telegram");
    }
    const response = await fetch(base, { signal: AbortSignal.timeout(600_000), redirect: "error" });
    if (!response.ok) return reject(`ответ ${response.status}`);
    const type = response.headers.get("content-type") || "";
    if (!/^video\/mp4\b/i.test(type)) { await response.body?.cancel(); return reject(`тип «${type}», а нужен video/mp4`); }
    const length = Number(response.headers.get("content-length") || 0);
    if (length > o.maxBytes) { await response.body?.cancel(); return reject(`слишком большой (${length} байт)`); }
    const buffer = Buffer.from(await response.arrayBuffer());
    if (buffer.length > o.maxBytes) return reject(`слишком большой (${buffer.length} байт)`);
    if (buffer.length < 1024 || buffer.toString("latin1", 4, 8) !== "ftyp") return reject("это не MP4");
    const seconds = mp4Duration(buffer);
    const expected = toSeconds(o.duration);
    if (seconds === null) return reject("в файле нет заголовка с длительностью");
    if (Math.abs(seconds - expected) > 2) return reject(`длительность ${seconds.toFixed(1)} с, а у Telegram ${o.duration}`);
    log(`зеркало, сообщение ${o.msg}: ролик принят — ${(buffer.length / 1048576).toFixed(1)} МБ, ${seconds.toFixed(1)} с, обложка совпала с Telegram`);
    return buffer;
  } catch (error) {
    return reject((error as Error).message);
  }
}
