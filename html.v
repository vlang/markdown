module markdown

import strings

fn C.md_html(orig_input &char, orig_input_size u32, process_output ProcessFn, userdata voidptr, parser_flags u32, renderer_flags u32) int

const need_html_esc_flag = 0x1
const need_url_esc_flag = 0x2
const md_html_flag_debug = 0x0001
const md_html_flag_verbatim_entities = 0x0002
const md_html_flag_skip_utf8_bom = 0x0004

type ProcessFn = fn (t &char, s u32, x voidptr)

fn write_data_cb(txt &char, size u32, userdata voidptr) {
	s := unsafe { tos(&u8(txt), int(size)) }
	mut sb := unsafe { &strings.Builder(userdata) }
	sb.write_string(s)
}

pub fn to_html(input string) string {
	cap := if input.len > 150 { input.len + input.len / 4 + 32 } else { 200 }
	mut wr := strings.new_builder(cap)
	C.md_html(voidptr(input.str), input.len, write_data_cb, &wr, C.MD_DIALECT_GITHUB,
		0)
	return wr.str().trim_space()
}

// is_valid_utf8 checks RFC 3629 UTF-8 validity in a single zero-alloc pass,
// skipping pure-ASCII 8-byte runs (inspired by Blood's `std/text/utf8.blood`).
@[direct_array_access]
pub fn is_valid_utf8(input string) bool {
	data := unsafe { input.str }
	n := input.len
	mut i := 0
	for i < n {
		for i + 8 <= n {
			mut chunk := u64(0)
			unsafe { vmemcpy(&chunk, data + i, 8) }
			if chunk & 0x8080808080808080 != 0 {
				break
			}
			i += 8
		}
		if i >= n {
			break
		}
		c := unsafe { data[i] }
		if c < 0x80 {
			i++
			continue
		}
		seq_len := if c & 0xe0 == 0xc0 {
			2
		} else if c & 0xf0 == 0xe0 {
			3
		} else if c & 0xf8 == 0xf0 {
			4
		} else {
			return false
		}
		if i + seq_len > n {
			return false
		}
		match seq_len {
			2 {
				if c < 0xc2 {
					return false
				}
			}
			3 {
				b1 := unsafe { data[i + 1] }
				if (c == 0xe0 && b1 < 0xa0) || (c == 0xed && b1 > 0x9f) {
					return false
				}
			}
			else {
				b1 := unsafe { data[i + 1] }
				if c > 0xf4 || (c == 0xf0 && b1 < 0x90) || (c == 0xf4 && b1 > 0x8f) {
					return false
				}
			}
		}
		for k := 1; k < seq_len; k++ {
			if unsafe { data[i + k] } & 0xc0 != 0x80 {
				return false
			}
		}
		i += seq_len
	}
	return true
}
