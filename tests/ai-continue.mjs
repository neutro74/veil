process.env.DEEPSEEK_API_KEY = 'test-key';
let calls = 0;
const sse = (parts) => new Response(new ReadableStream({ start(c) { c.enqueue(new TextEncoder().encode(parts)); c.close(); } }), { status: 200, headers: { 'content-type': 'text/event-stream' } });
globalThis.fetch = async () => {
  calls++;
  if (calls === 1) return sse('data: {"choices":[{"delta":{"content":"abc"},"finish_reason":null}]}\n\ndata: {"choices":[{"delta":{},"finish_reason":"length"}]}\n\ndata: [DONE]\n\n');
  return sse('data: {"choices":[{"delta":{"content":"def"},"finish_reason":null}]}\n\ndata: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\ndata: [DONE]\n\n');
};
const { aiChat } = await import('../server/ai.mjs');
const res = await aiChat(Buffer.from(JSON.stringify({ messages: [{ role: 'system', content: 's' }, { role: 'user', content: 'u' }] })), new AbortController().signal);
let out = '';
for await (const c of res.stream) out += c.toString();
console.log(JSON.stringify({ calls, out }));
