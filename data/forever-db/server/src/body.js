// reading request bodies with a size limit (audit 2026-12-26 #12: only /upload had one; a body sent without a content-length
// was read whole, however large)

// the body as text, or null once it passes max bytes (read piece by piece, so a body sent without a
// content-length can't be bigger than max in memory either; audit 2026-12-13)
export async function readCapped(request, max) {
  if (!request.body) return "";
  const reader = request.body.getReader();
  const dec = new TextDecoder();
  const parts = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > max) { try { await reader.cancel(); } catch (e) { /* closed */ } return null; }
    parts.push(dec.decode(value, { stream: true }));     // text as it comes: the bytes aren't kept (memory)
  }
  parts.push(dec.decode());
  return parts.join("");
}

export const SMALL = 64 * 1024;            // names, messages, settings
export const MEDIUM = 2 * 1024 * 1024;     // a picture, a list of answers or route changes
export const LARGE = 6 * 1024 * 1024;      // a bug report with its screenshots, the owner's test lists

// a JSON object from the body; throws when it's too large, not JSON, or not an object (so `.catch(() => ({}))` /
// `.catch(() => null)` work as they did with request.json(), and a body of `null` or `5` can't reach a handler; audit #11)
export async function readJson(request, max = SMALL) {
  if (Number(request.headers.get("content-length") || 0) > max) throw new Error("too large");
  const text = await readCapped(request, max);
  if (text === null) throw new Error("too large");
  const v = JSON.parse(text);
  if (!v || typeof v !== "object" || Array.isArray(v)) throw new Error("not an object");
  return v;
}
