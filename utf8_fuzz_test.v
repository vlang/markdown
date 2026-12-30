import markdown

fn test_is_valid_utf8_ascii_and_multibyte() {
	assert markdown.is_valid_utf8('') == true
	assert markdown.is_valid_utf8('Hello, Vlang + Blood! 1234567890') == true
	assert markdown.is_valid_utf8('Café 🚀 日本語 — résumé') == true
	assert markdown.is_valid_utf8('x'.repeat(257) + '🚀' + 'y'.repeat(17)) == true
}

fn test_is_valid_utf8_rejects_malformed_sequences() {
	// Lone continuation byte
	assert markdown.is_valid_utf8([u8(0x80)].bytestr()) == false
	// Overlong '/' (0xc0 0xaf)
	assert markdown.is_valid_utf8([u8(0xc0), 0xaf].bytestr()) == false
	// UTF-16 surrogate U+D800 (0xed 0xa0 0x80)
	assert markdown.is_valid_utf8([u8(0xed), 0xa0, 0x80].bytestr()) == false
	// Truncated 2-, 3-, and 4-byte sequences at EOF
	assert markdown.is_valid_utf8([u8(0xc3)].bytestr()) == false
	assert markdown.is_valid_utf8([u8(0xe2), 0x82].bytestr()) == false
	assert markdown.is_valid_utf8([u8(0xf0), 0x9f, 0x9a].bytestr()) == false
	// Above U+10FFFF (0xf4 0x90 0x80 0x80)
	assert markdown.is_valid_utf8([u8(0xf4), 0x90, 0x80, 0x80].bytestr()) == false
	// Invalid BOM-like bytes 0xfe / 0xff
	assert markdown.is_valid_utf8([u8(0xfe), 0xff].bytestr()) == false
}

fn test_malformed_utf8_and_nul_bytes_do_not_crash_renderers() {
	malformed_inputs := [
		[u8(0x80), 0xff, 0xc0, 0xaf, 0xed, 0xa0, 0x80].bytestr(),
		'# Heading ' + [u8(0xf0), 0x9f].bytestr() + '\n\n' + 'Body\x00with\x00nuls',
		'[link](' + [u8(0xe2), 0x82].bytestr() + ' "' + [u8(0xc1), 0x81].bytestr() + '")',
		'```v\x00code\n' + [u8(0xff), 0xfe].bytestr() + '\n```',
		'> ' + [u8(0xf4), 0x90, 0x80, 0x80].bytestr() + ' &bogus; &#999999999; &;',
	]
	for sample in malformed_inputs {
		_ = markdown.to_html(sample)
		_ = markdown.to_html_experimental(sample)
		_ = markdown.to_plain(sample)
	}
}

fn test_adversarial_nesting_and_deterministic_fuzz_corpus() {
	adversarial := [
		'['.repeat(200) + 'text' + ']'.repeat(200),
		'*'.repeat(200) + 'bold' + '*'.repeat(200),
		'> '.repeat(64) + 'deep quote',
		'`'.repeat(50) + ' <script> & " \' ' + '`'.repeat(50),
	]
	for sample in adversarial {
		html_out := markdown.to_html_experimental(sample)
		assert html_out.len > 0
		_ = markdown.to_html(sample)
		_ = markdown.to_plain(sample)
	}

	// Deterministic pseudo-random byte corpus mixing Markdown tokens and malformed UTF-8.
	vocab := [u8(`#`), ` `, `*`, `_`, `[`, `]`, `(`, `)`, `\``, `>`, `\n`, `&`, `<`, `>`, `"`,
		`'`, `\0`, 0x80, 0xc0, 0xed, 0xf0, 0xff, `a`, `b`]
	mut state := u64(0x9e3779b97f4a7c15)
	for _ in 0 .. 64 {
		mut buf := []u8{len: 96}
		for i in 0 .. buf.len {
			state ^= state << 13
			state ^= state >> 7
			state ^= state << 17
			buf[i] = vocab[int(state % u64(vocab.len))]
		}
		doc := buf.bytestr()
		_ = markdown.to_html(doc)
		_ = markdown.to_html_experimental(doc)
		_ = markdown.to_plain(doc)
	}
}

fn test_heading_id_and_html_escaping_zero_copy_parity() {
	assert markdown.to_html_experimental('# A &amp; B & C! 123') == '<h1 id="a-and-b-and-c-123">A & B &amp; C! 123</h1>'
	assert markdown.to_html_experimental('Plain text without special chars') == '<p>Plain text without special chars</p>'
	assert markdown.to_html_experimental('a & b < c > d') == '<p>a &amp; b &lt; c &gt; d</p>'
	assert markdown.to_html(r'[x](https://a.example?x=1&y=2 "t\"q")') == '<p><a href="https://a.example?x=1&amp;y=2" title="t&quot;q">x</a></p>'
	assert markdown.to_html_experimental('[x](https://a.example?x=1&y=2 "t")') == '<p><a href="https://a.example?x=1&amp;amp;y=2" title="t">x</a></p>'
}
