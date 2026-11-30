"""Turn Godot's exported index.html into an artifact page body with the loader patch."""
import re
import sys

src, dst = sys.argv[1], sys.argv[2]
s = open(src).read()
head = re.search(r"<head>(.*?)</head>", s, re.S).group(1)
body = re.search(r"<body>(.*?)</body>", s, re.S).group(1)
head = re.sub(r'<meta (charset|name="viewport")[^>]*>\s*', "", head)
patch = """<script>
// The host only serves known file types, so the game data and engine use .wasm names,
// and the engine is gzipped to fit the size limit. Unpack it on the fly.
(() => {
	const realFetch = window.fetch.bind(window);
	window.fetch = async (input, init) => {
		const url = typeof input === 'string' ? input : input.url;
		if (url.endsWith('index.pck')) return realFetch(url.replace(/index\\.pck$/, 'game-pck.wasm'), init);
		if (!url.endsWith('index.wasm')) return realFetch(input, init);
		const res = await realFetch(url.replace(/index\\.wasm$/, 'engine.gz.wasm'), init);
		const buf = await res.arrayBuffer();
		const b = new Uint8Array(buf, 0, 2);
		const out = (b[0] === 0x1f && b[1] === 0x8b) ? new Blob([buf]).stream().pipeThrough(new DecompressionStream('gzip')) : buf;
		return new Response(out, { headers: { 'Content-Type': 'application/wasm' } });
	};
})();
</script>
<script src="index.js"></script>"""
assert '<script src="index.js"></script>' in body
body = body.replace('<script src="index.js"></script>', patch, 1)
open(dst, "w").write(head.strip() + "\n<style>html,body{height:100%;background:#0d1a12;}</style>\n" + body.strip() + "\n")
