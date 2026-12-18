// 词法分析：C 子集的 token 化。

#[derive(Debug, Clone, PartialEq)]
pub enum Tok {
    Ident(String),
    Num(i64),
    Str(Vec<u8>),
    Punct(&'static str),
    Eof,
}

#[derive(Debug, Clone)]
pub struct Token {
    pub tok: Tok,
    pub line: usize,
}

// 多字符运算符必须排在前面，保证最长匹配。
const PUNCTS: &[&str] = &[
    "<<=", ">>=", "<=", ">=", "==", "!=", "&&", "||", "<<", ">>", "++", "--", "+=", "-=", "*=",
    "/=", "%=", "&=", "|=", "^=", "->", "(", ")", "{", "}", "[", "]", ";", ",", "=", "+", "-",
    "*", "/", "%", "&", "|", "^", "~", "!", "<", ">", "?", ":", ".",
];

struct Lexer<'a> {
    src: &'a [u8],
    pos: usize,
    line: usize,
}

pub fn lex(src: &str) -> Result<Vec<Token>, String> {
    let mut lx = Lexer { src: src.as_bytes(), pos: 0, line: 1 };
    let mut out = Vec::new();
    loop {
        lx.skip_blank()?;
        if lx.pos >= lx.src.len() {
            out.push(Token { tok: Tok::Eof, line: lx.line });
            return Ok(out);
        }
        let line = lx.line;
        let c = lx.src[lx.pos];
        if c.is_ascii_alphabetic() || c == b'_' {
            let start = lx.pos;
            while lx.pos < lx.src.len() {
                let c = lx.src[lx.pos];
                if c.is_ascii_alphanumeric() || c == b'_' {
                    lx.pos += 1;
                } else {
                    break;
                }
            }
            let s = String::from_utf8_lossy(&lx.src[start..lx.pos]).to_string();
            out.push(Token { tok: Tok::Ident(s), line });
        } else if c.is_ascii_digit() {
            let v = lx.number()?;
            out.push(Token { tok: Tok::Num(v), line });
        } else if c == b'"' {
            let v = lx.string_lit()?;
            out.push(Token { tok: Tok::Str(v), line });
        } else if c == b'\'' {
            let v = lx.char_lit()?;
            out.push(Token { tok: Tok::Num(v as i64), line });
        } else {
            let mut matched = None;
            for p in PUNCTS {
                let pb = p.as_bytes();
                if lx.src.len() >= lx.pos + pb.len() && &lx.src[lx.pos..lx.pos + pb.len()] == pb {
                    matched = Some(*p);
                    break;
                }
            }
            match matched {
                Some(p) => {
                    lx.pos += p.len();
                    out.push(Token { tok: Tok::Punct(p), line });
                }
                None => {
                    return Err(format!(
                        "第 {} 行：无法识别的字符 '{}'",
                        line, c as char
                    ))
                }
            }
        }
    }
}

impl<'a> Lexer<'a> {
    fn skip_blank(&mut self) -> Result<(), String> {
        loop {
            if self.pos >= self.src.len() {
                return Ok(());
            }
            let c = self.src[self.pos];
            if c == b'\n' {
                self.line += 1;
                self.pos += 1;
            } else if c == b' ' || c == b'\t' || c == b'\r' {
                self.pos += 1;
            } else if c == b'/' && self.pos + 1 < self.src.len() && self.src[self.pos + 1] == b'/' {
                while self.pos < self.src.len() && self.src[self.pos] != b'\n' {
                    self.pos += 1;
                }
            } else if c == b'/' && self.pos + 1 < self.src.len() && self.src[self.pos + 1] == b'*' {
                self.pos += 2;
                loop {
                    if self.pos + 1 >= self.src.len() {
                        return Err(format!("第 {} 行：块注释没有闭合", self.line));
                    }
                    if self.src[self.pos] == b'\n' {
                        self.line += 1;
                    }
                    if self.src[self.pos] == b'*' && self.src[self.pos + 1] == b'/' {
                        self.pos += 2;
                        break;
                    }
                    self.pos += 1;
                }
            } else {
                return Ok(());
            }
        }
    }

    fn number(&mut self) -> Result<i64, String> {
        let start = self.pos;
        if self.src[self.pos] == b'0'
            && self.pos + 1 < self.src.len()
            && (self.src[self.pos + 1] == b'x' || self.src[self.pos + 1] == b'X')
        {
            self.pos += 2;
            let hstart = self.pos;
            while self.pos < self.src.len() && self.src[self.pos].is_ascii_hexdigit() {
                self.pos += 1;
            }
            if hstart == self.pos {
                return Err(format!("第 {} 行：0x 后缺少十六进制数字", self.line));
            }
            let s = std::str::from_utf8(&self.src[hstart..self.pos]).unwrap();
            let v = u64::from_str_radix(s, 16)
                .map_err(|_| format!("第 {} 行：十六进制常量溢出", self.line))?;
            return Ok(v as i64);
        }
        while self.pos < self.src.len() && self.src[self.pos].is_ascii_digit() {
            self.pos += 1;
        }
        let end = self.pos;
        // 忽略 u/l 后缀
        while self.pos < self.src.len()
            && (self.src[self.pos] == b'u'
                || self.src[self.pos] == b'U'
                || self.src[self.pos] == b'l'
                || self.src[self.pos] == b'L')
        {
            self.pos += 1;
        }
        let s = std::str::from_utf8(&self.src[start..end]).unwrap();
        s.parse::<i64>()
            .map_err(|_| format!("第 {} 行：十进制常量溢出", self.line))
    }

    fn escape(&mut self, quote: u8) -> Result<u8, String> {
        // 当前 self.pos 指向反斜杠
        self.pos += 1;
        if self.pos >= self.src.len() {
            return Err(format!("第 {} 行：转义序列不完整", self.line));
        }
        let c = self.src[self.pos];
        self.pos += 1;
        let v = match c {
            b'n' => b'\n',
            b't' => b'\t',
            b'r' => b'\r',
            b'0' => 0u8,
            b'\\' => b'\\',
            b'\'' => b'\'',
            b'"' => b'"',
            _ => {
                if c == quote {
                    quote
                } else {
                    return Err(format!("第 {} 行：不支持的转义 \\{}", self.line, c as char));
                }
            }
        };
        Ok(v)
    }

    fn string_lit(&mut self) -> Result<Vec<u8>, String> {
        self.pos += 1; // 跳过开头的 "
        let mut out = Vec::new();
        loop {
            if self.pos >= self.src.len() {
                return Err(format!("第 {} 行：字符串没有闭合", self.line));
            }
            let c = self.src[self.pos];
            if c == b'"' {
                self.pos += 1;
                break;
            }
            if c == b'\n' {
                return Err(format!("第 {} 行：字符串中出现换行", self.line));
            }
            if c == b'\\' {
                out.push(self.escape(b'"')?);
            } else {
                out.push(c);
                self.pos += 1;
            }
        }
        Ok(out)
    }

    fn char_lit(&mut self) -> Result<u8, String> {
        self.pos += 1; // 跳过开头的 '
        if self.pos >= self.src.len() {
            return Err(format!("第 {} 行：字符常量没有闭合", self.line));
        }
        let v = if self.src[self.pos] == b'\\' {
            self.escape(b'\'')?
        } else {
            let c = self.src[self.pos];
            self.pos += 1;
            c
        };
        if self.pos >= self.src.len() || self.src[self.pos] != b'\'' {
            return Err(format!("第 {} 行：字符常量没有闭合", self.line));
        }
        self.pos += 1;
        Ok(v)
    }
}
