// 递归下降语法分析：生成 ast::Program。

use crate::ast::*;
use crate::lexer::{Tok, Token};
use std::collections::HashMap;

pub struct Parser {
    toks: Vec<Token>,
    pos: usize,
    typedefs: HashMap<String, Type>,
}

// 二元运算符优先级（数值越大绑定越紧）
const BINOPS: &[(&str, u8)] = &[
    ("||", 1),
    ("&&", 2),
    ("|", 3),
    ("^", 4),
    ("&", 5),
    ("==", 6),
    ("!=", 6),
    ("<", 7),
    ("<=", 7),
    (">", 7),
    (">=", 7),
    ("<<", 8),
    (">>", 8),
    ("+", 9),
    ("-", 9),
    ("*", 10),
    ("/", 10),
    ("%", 10),
];

pub fn parse(toks: Vec<Token>) -> Result<Program, String> {
    let mut p = Parser { toks, pos: 0, typedefs: HashMap::new() };
    p.program()
}

impl Parser {
    fn line(&self) -> usize {
        self.toks.get(self.pos).map(|t| t.line).unwrap_or(0)
    }

    fn peek(&self) -> &Tok {
        &self.toks[self.pos.min(self.toks.len() - 1)].tok
    }

    fn peek_at(&self, k: usize) -> &Tok {
        let i = (self.pos + k).min(self.toks.len() - 1);
        &self.toks[i].tok
    }

    fn bump(&mut self) -> Tok {
        let t = self.toks[self.pos.min(self.toks.len() - 1)].tok.clone();
        if self.pos < self.toks.len() {
            self.pos += 1;
        }
        t
    }

    fn at_punct(&self, p: &str) -> bool {
        matches!(self.peek(), Tok::Punct(q) if *q == p)
    }

    fn eat_punct(&mut self, p: &str) -> bool {
        if self.at_punct(p) {
            self.bump();
            true
        } else {
            false
        }
    }

    fn expect_punct(&mut self, p: &str) -> Result<(), String> {
        if self.eat_punct(p) {
            Ok(())
        } else {
            Err(format!("第 {} 行：期望 '{}'，实际是 {:?}", self.line(), p, self.peek()))
        }
    }

    fn at_kw(&self, k: &str) -> bool {
        matches!(self.peek(), Tok::Ident(s) if s == k)
    }

    fn eat_kw(&mut self, k: &str) -> bool {
        if self.at_kw(k) {
            self.bump();
            true
        } else {
            false
        }
    }

    fn expect_ident(&mut self) -> Result<String, String> {
        match self.peek().clone() {
            Tok::Ident(s) => {
                if is_keyword(&s) {
                    return Err(format!("第 {} 行：'{}' 是关键字，不能作为标识符", self.line(), s));
                }
                self.bump();
                Ok(s)
            }
            other => Err(format!("第 {} 行：期望标识符，实际是 {:?}", self.line(), other)),
        }
    }

    fn is_type_start(&self) -> bool {
        match self.peek() {
            Tok::Ident(s) if s == "int" || s == "char" || s == "void"
                || s == "unsigned" || s == "signed" || s == "short" || s == "long"
                || s == "const" || s == "volatile" => true,
            Tok::Ident(s) => self.typedefs.contains_key(s),
            _ => false,
        }
    }

    fn parse_base_type(&mut self) -> Result<Type, String> {
        let line = self.line();
        let mut result: Option<Type> = None;
        let mut saw_modifier = false;
        loop {
            match self.peek().clone() {
                Tok::Ident(s) if s == "unsigned" || s == "signed" => {
                    saw_modifier = true;
                    self.bump();
                }
                Tok::Ident(s) if s == "long" || s == "short" => {
                    saw_modifier = true;
                    self.bump();
                    if result.is_none() {
                        result = Some(Type::Int);
                    }
                }
                Tok::Ident(s) if s == "const" || s == "volatile" => {
                    self.bump();
                }
                Tok::Ident(s) if s == "int" => {
                    self.bump();
                    result = Some(match result {
                        Some(Type::Char) => Type::Char,
                        _ => Type::Int,
                    });
                }
                Tok::Ident(s) if s == "char" => {
                    self.bump();
                    result = Some(Type::Char);
                }
                Tok::Ident(s) if s == "void" => {
                    self.bump();
                    result = Some(Type::Void);
                }
                Tok::Ident(s) => {
                    if let Some(t) = self.typedefs.get(&s).cloned() {
                        self.bump();
                        result = Some(t);
                    } else {
                        break;
                    }
                }
                _ => break,
            }
        }
        match result {
            Some(t) => Ok(t),
            None if saw_modifier => Ok(Type::Int),
            None => Err(format!("第 {} 行：期望类型，实际是 {:?}", line, self.peek())),
        }
    }

    fn skip_enum_body(&mut self) -> Result<(), String> {
        while !self.at_punct("}") {
            if matches!(self.peek(), Tok::Eof) {
                return Err(format!("第 {} 行：enum 没有闭合", self.line()));
            }
            self.bump();
        }
        self.expect_punct("}")?;
        Ok(())
    }

    fn program(&mut self) -> Result<Program, String> {
        let mut globals = Vec::new();
        let mut funcs = Vec::new();
        while !matches!(self.peek(), Tok::Eof) {
            let mut is_typedef = false;
            let mut is_extern = false;
            loop {
                if self.eat_kw("typedef") {
                    is_typedef = true;
                    continue;
                }
                if self.eat_kw("extern") {
                    is_extern = true;
                    continue;
                }
                if self.eat_kw("static") || self.eat_kw("inline") {
                    continue;
                }
                break;
            }

            // typedef enum { ... } Name; / enum Name { ... };
            if self.at_kw("enum") {
                self.bump();
                if !self.at_punct("{") {
                    if matches!(self.peek(), Tok::Ident(_)) {
                        self.bump();
                    }
                }
                if self.eat_punct("{") {
                    self.skip_enum_body()?;
                }
                if is_typedef {
                    let name = self.expect_ident()?;
                    self.typedefs.insert(name, Type::Int);
                    while self.eat_punct(",") {
                        let n = self.expect_ident()?;
                        self.typedefs.insert(n, Type::Int);
                    }
                }
                self.expect_punct(";")?;
                continue;
            }

            let base = self.parse_base_type()?;
            let mut ty = base.clone();
            while self.eat_punct("*") {
                ty = Type::Ptr(Box::new(ty));
            }
            let name = self.expect_ident()?;

            if is_typedef {
                self.typedefs.insert(name, ty.clone());
                while self.eat_punct(",") {
                    let mut t2 = ty.clone();
                    while self.eat_punct("*") {
                        t2 = Type::Ptr(Box::new(t2));
                    }
                    let n2 = self.expect_ident()?;
                    self.typedefs.insert(n2, t2);
                }
                self.expect_punct(";")?;
                continue;
            }

            if self.at_punct("(") {
                self.bump();
                let params = self.parse_params()?;
                if self.eat_punct(";") {
                    continue;
                }
                if is_extern {
                    return Err(format!("第 {} 行：extern 函数不能有函数体", self.line()));
                }
                let body = self.parse_block()?;
                funcs.push(Func { name, ret: ty, params, body });
            } else {
                if is_extern {
                    while !self.eat_punct(";") {
                        if matches!(self.peek(), Tok::Eof) {
                            return Err(format!("第 {} 行：extern 声明未结束", self.line()));
                        }
                        self.bump();
                    }
                    continue;
                }
                let (dty, len, init) = self.parse_declarator_tail(ty)?;
                self.check_global_init(&dty, len, &init)?;
                globals.push(GlobalVar { ty: dty, name, len, init });
                while self.eat_punct(",") {
                    let mut t2 = base.clone();
                    while self.eat_punct("*") {
                        t2 = Type::Ptr(Box::new(t2));
                    }
                    let n2 = self.expect_ident()?;
                    let (dt2, l2, i2) = self.parse_declarator_tail(t2)?;
                    self.check_global_init(&dt2, l2, &i2)?;
                    globals.push(GlobalVar { ty: dt2, name: n2, len: l2, init: i2 });
                }
                self.expect_punct(";")?;
            }
        }
        Ok(Program { globals, funcs })
    }

    fn check_global_init(&self, ty: &Type, len: usize, init: &Option<Init>) -> Result<(), String> {
        if let Type::Void = ty {
            return Err("void 变量不合法".into());
        }
        if let Some(Init::Str(_)) = init {
            if len == 0 {
                return Err("字符串初始化只用于 char 数组".into());
            }
        }
        Ok(())
    }

    fn parse_params(&mut self) -> Result<Vec<(Type, String)>, String> {
        let mut params = Vec::new();
        if self.eat_punct(")") {
            return Ok(params);
        }
        // (void) 表示无参数
        if self.at_kw("void") && matches!(self.peek_at(1), Tok::Punct(")")) {
            self.bump();
            self.expect_punct(")")?;
            return Ok(params);
        }
        loop {
            let base = self.parse_base_type()?;
            let mut ty = base;
            while self.eat_punct("*") {
                ty = Type::Ptr(Box::new(ty));
            }
            let name = self.expect_ident()?;
            if self.eat_punct("[") {
                self.expect_punct("]")?;
                ty = Type::Ptr(Box::new(ty));
            }
            params.push((ty, name));
            if !self.eat_punct(",") {
                break;
            }
        }
        self.expect_punct(")")?;
        Ok(params)
    }

    // 解析 name 之后的部分：数组维度 + 初始化器
    fn parse_declarator_tail(
        &mut self,
        mut ty: Type,
    ) -> Result<(Type, usize, Option<Init>), String> {
        let mut len = 0usize;
        let mut empty_arr = false;
        if self.eat_punct("[") {
            if self.eat_punct("]") {
                empty_arr = true;
            } else {
                let n = self.const_int()?;
                if n <= 0 {
                    return Err(format!("第 {} 行：数组长度必须为正", self.line()));
                }
                len = n as usize;
                self.expect_punct("]")?;
            }
        }
        let mut init = None;
        if self.eat_punct("=") {
            if let Tok::Str(bytes) = self.peek().clone() {
                if len > 0 || empty_arr {
                    self.bump();
                    if empty_arr {
                        len = bytes.len() + 1;
                    }
                    if ty != Type::Char {
                        return Err(format!("第 {} 行：字符串初始化需要 char 数组", self.line()));
                    }
                    ty = Type::Char;
                    init = Some(Init::Str(bytes));
                } else {
                    init = Some(Init::Expr(self.assign()?));
                }
            } else if self.eat_punct("{") {
                let mut items = Vec::new();
                if !self.at_punct("}") {
                    loop {
                        items.push(self.assign()?);
                        if !self.eat_punct(",") {
                            break;
                        }
                        if self.at_punct("}") {
                            break;
                        }
                    }
                }
                self.expect_punct("}")?;
                if empty_arr {
                    len = items.len();
                }
                init = Some(Init::List(items));
            } else {
                init = Some(Init::Expr(self.assign()?));
            }
        } else if empty_arr {
            return Err(format!("第 {} 行：空维度数组必须有初始化器", self.line()));
        }
        Ok((ty, len, init))
    }

    fn const_int(&mut self) -> Result<i64, String> {
        // 仅支持整型常量（含负号）
        let mut neg = false;
        while self.eat_punct("-") {
            neg = !neg;
        }
        match self.peek().clone() {
            Tok::Num(v) => {
                self.bump();
                Ok(if neg { -v } else { v })
            }
            other => Err(format!("第 {} 行：期望整型常量，实际是 {:?}", self.line(), other)),
        }
    }

    fn parse_block(&mut self) -> Result<Stmt, String> {
        self.expect_punct("{")?;
        let mut items = Vec::new();
        while !self.at_punct("}") {
            if matches!(self.peek(), Tok::Eof) {
                return Err(format!("第 {} 行：代码块没有闭合", self.line()));
            }
            items.push(self.stmt()?);
        }
        self.expect_punct("}")?;
        Ok(Stmt::Block(items))
    }

    fn stmt(&mut self) -> Result<Stmt, String> {
        if self.at_punct("{") {
            return self.parse_block();
        }
        if self.eat_punct(";") {
            return Ok(Stmt::Empty);
        }
        if self.is_type_start() {
            let base = self.parse_base_type()?;
            let mut items = Vec::new();
            loop {
                let mut ty = base.clone();
                while self.eat_punct("*") {
                    ty = Type::Ptr(Box::new(ty));
                }
                let name = self.expect_ident()?;
                let (dty, len, init) = self.parse_declarator_tail(ty)?;
                if let Type::Void = dty {
                    return Err(format!("第 {} 行：void 变量不合法", self.line()));
                }
                items.push((dty, name, len, init));
                if !self.eat_punct(",") {
                    break;
                }
            }
            self.expect_punct(";")?;
            return Ok(Stmt::Decl(items));
        }
        if self.eat_kw("if") {
            self.expect_punct("(")?;
            let cond = self.expr()?;
            self.expect_punct(")")?;
            let then = Box::new(self.sub_stmt()?);
            let els = if self.eat_kw("else") {
                Some(Box::new(self.sub_stmt()?))
            } else {
                None
            };
            return Ok(Stmt::If(cond, then, els));
        }
        if self.eat_kw("while") {
            self.expect_punct("(")?;
            let cond = self.expr()?;
            self.expect_punct(")")?;
            let body = Box::new(self.sub_stmt()?);
            return Ok(Stmt::While(cond, body));
        }
        if self.eat_kw("for") {
            self.expect_punct("(")?;
            let init = if self.at_punct(";") {
                self.bump();
                None
            } else if self.is_type_start() {
                Some(Box::new(self.stmt()?))
            } else {
                let e = self.expr()?;
                self.expect_punct(";")?;
                Some(Box::new(Stmt::Expr(e)))
            };
            let cond = if self.at_punct(";") {
                None
            } else {
                Some(self.expr()?)
            };
            self.expect_punct(";")?;
            let step = if self.at_punct(")") {
                None
            } else {
                Some(self.expr()?)
            };
            self.expect_punct(")")?;
            let body = Box::new(self.sub_stmt()?);
            return Ok(Stmt::For(init, cond, step, body));
        }
        if self.eat_kw("return") {
            if self.eat_punct(";") {
                return Ok(Stmt::Return(None));
            }
            let e = self.expr()?;
            self.expect_punct(";")?;
            return Ok(Stmt::Return(Some(e)));
        }
        if self.eat_kw("break") {
            self.expect_punct(";")?;
            return Ok(Stmt::Break);
        }
        if self.eat_kw("continue") {
            self.expect_punct(";")?;
            return Ok(Stmt::Continue);
        }
        let e = self.expr()?;
        self.expect_punct(";")?;
        Ok(Stmt::Expr(e))
    }

    // 语句体：允许单条语句或复合块
    fn sub_stmt(&mut self) -> Result<Stmt, String> {
        self.stmt()
    }

    fn expr(&mut self) -> Result<Expr, String> {
        self.assign()
    }

    fn assign(&mut self) -> Result<Expr, String> {
        let lhs = self.binary(1)?;
        let op = match self.peek() {
            Tok::Punct(p) => *p,
            _ => return Ok(lhs),
        };
        let compound = match op {
            "=" => Some(""),
            "+=" => Some("+"),
            "-=" => Some("-"),
            "*=" => Some("*"),
            "/=" => Some("/"),
            "%=" => Some("%"),
            "&=" => Some("&"),
            "|=" => Some("|"),
            "^=" => Some("^"),
            "<<=" => Some("<<"),
            ">>=" => Some(">>"),
            _ => None,
        };
        match compound {
            None => Ok(lhs),
            Some(cop) => {
                self.bump();
                let rhs = self.assign()?;
                if cop.is_empty() {
                    Ok(Expr::Assign(Box::new(lhs), Box::new(rhs)))
                } else {
                    Ok(Expr::Compound(cop.to_string(), Box::new(lhs), Box::new(rhs)))
                }
            }
        }
    }

    fn binary(&mut self, min_prec: u8) -> Result<Expr, String> {
        let mut lhs = self.unary()?;
        loop {
            let found = match self.peek() {
                Tok::Punct(p) => BINOPS.iter().find(|(op, _)| op == p).copied(),
                _ => None,
            };
            let (op, prec) = match found {
                Some(x) => x,
                None => break,
            };
            if prec < min_prec {
                break;
            }
            self.bump();
            let rhs = self.binary(prec + 1)?;
            lhs = Expr::Bin(op.to_string(), Box::new(lhs), Box::new(rhs));
        }
        Ok(lhs)
    }

    fn unary(&mut self) -> Result<Expr, String> {
        if self.eat_punct("-") {
            let e = self.unary()?;
            return Ok(Expr::Un("-".into(), Box::new(e)));
        }
        if self.eat_punct("+") {
            return self.unary();
        }
        if self.eat_punct("~") {
            let e = self.unary()?;
            return Ok(Expr::Un("~".into(), Box::new(e)));
        }
        if self.eat_punct("!") {
            let e = self.unary()?;
            return Ok(Expr::Un("!".into(), Box::new(e)));
        }
        if self.eat_punct("*") {
            let e = self.unary()?;
            return Ok(Expr::Un("*".into(), Box::new(e)));
        }
        if self.eat_punct("&") {
            let e = self.unary()?;
            return Ok(Expr::Un("&".into(), Box::new(e)));
        }
        if self.eat_punct("++") {
            let e = self.unary()?;
            return Ok(Expr::Pre("++".into(), Box::new(e)));
        }
        if self.eat_punct("--") {
            let e = self.unary()?;
            return Ok(Expr::Pre("--".into(), Box::new(e)));
        }
        if self.at_kw("sizeof") {
            self.bump();
            if self.at_punct("(") && self.type_follows_paren() {
                self.bump();
                let mut ty = self.parse_base_type()?;
                while self.eat_punct("*") {
                    ty = Type::Ptr(Box::new(ty));
                }
                self.expect_punct(")")?;
                return Ok(Expr::Sizeof(ty));
            }
            let e = self.unary()?;
            return Ok(Expr::SizeofExpr(Box::new(e)));
        }
        if self.at_punct("(") && self.type_follows_paren() {
            self.bump();
            let mut ty = self.parse_base_type()?;
            while self.eat_punct("*") {
                ty = Type::Ptr(Box::new(ty));
            }
            self.expect_punct(")")?;
            let e = self.unary()?;
            return Ok(Expr::Cast(ty, Box::new(e)));
        }
        self.postfix()
    }

    fn type_follows_paren(&self) -> bool {
        match self.peek_at(1) {
            Tok::Ident(s) if s == "int" || s == "char" || s == "void"
                || s == "unsigned" || s == "signed" || s == "short" || s == "long"
                || s == "const" || s == "volatile" => true,
            Tok::Ident(s) => self.typedefs.contains_key(s),
            _ => false,
        }
    }

    fn postfix(&mut self) -> Result<Expr, String> {
        let mut e = self.primary()?;
        loop {
            if self.eat_punct("[") {
                let idx = self.expr()?;
                self.expect_punct("]")?;
                e = Expr::Index(Box::new(e), Box::new(idx));
            } else if self.eat_punct("(") {
                let name = match e {
                    Expr::Var(n) => n,
                    _ => return Err(format!("第 {} 行：只支持按名字调用函数", self.line())),
                };
                let mut args = Vec::new();
                if !self.at_punct(")") {
                    loop {
                        args.push(self.assign()?);
                        if !self.eat_punct(",") {
                            break;
                        }
                    }
                }
                self.expect_punct(")")?;
                e = Expr::Call(name, args);
            } else if self.eat_punct("++") {
                e = Expr::Post("++".into(), Box::new(e));
            } else if self.eat_punct("--") {
                e = Expr::Post("--".into(), Box::new(e));
            } else {
                break;
            }
        }
        Ok(e)
    }

    fn primary(&mut self) -> Result<Expr, String> {
        let line = self.line();
        match self.peek().clone() {
            Tok::Num(v) => {
                self.bump();
                Ok(Expr::Num(v))
            }
            Tok::Str(bytes) => {
                self.bump();
                Ok(Expr::Str(bytes))
            }
            Tok::Ident(name) => {
                if is_keyword(&name) {
                    return Err(format!("第 {} 行：关键字 '{}' 不能出现在表达式中", line, name));
                }
                self.bump();
                Ok(Expr::Var(name))
            }
            Tok::Punct("(") => {
                self.bump();
                let e = self.expr()?;
                self.expect_punct(")")?;
                Ok(e)
            }
            other => Err(format!("第 {} 行：无法解析的表达式起点 {:?}", line, other)),
        }
    }
}

fn is_keyword(s: &str) -> bool {
    matches!(
        s,
        "int" | "char" | "void" | "if" | "else" | "while" | "for" | "return" | "break"
            | "continue" | "sizeof" | "do" | "switch" | "case" | "default" | "struct"
            | "typedef" | "const" | "static" | "unsigned" | "signed" | "long" | "short"
            | "goto" | "extern" | "enum" | "union" | "volatile" | "register"
    )
}
