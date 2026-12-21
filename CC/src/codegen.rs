// 代码生成：把 AST 翻译成 customasm 可汇编的文本。
//
// 约定（与硬件/ISA 对齐）：
//   代码区     : word 0x000 - 0x2FF（最多 768 条指令）
//   全局数据区 : word 0x300 起向上
//   软件栈     : word 0x3FF 起向下（r14/sp 指向栈顶元素）
//   帧指针     : r13（进入函数时保存调用者的 r13，并指向入口 sp）
//   表达式临时 : 硬件栈 push/pop（r1 为累加器，r2 为右操作数/地址）
//   返回值     : r1
//   参数       : 调用者按源码顺序压入软件栈，参数 i 位于 r13 + (n-1-i)
//   char       : 用 store_8/load_8 存取，其余类型按 word 存取

use crate::ast::*;
use std::collections::{BTreeMap, HashMap};

pub const CODE_LIMIT: usize = 0x300;
pub const DATA_BASE: usize = 0x300;
pub const STACK_TOP: u32 = 0x400;
pub const STACK_MIN: usize = 0x3E0;

#[derive(Clone, Debug)]
enum Loc {
    Global(usize),
    Frame(i64), // 相对 r13 的偏移，局部变量为负，参数为非负
}

#[derive(Clone, Debug)]
struct VarInfo {
    ty: Type,
    is_array: bool,
    len: usize,
    loc: Loc,
}

#[derive(Clone, Debug)]
struct FuncSig {
    ret: Type,
    nparams: usize,
}

pub struct Gen {
    lines: Vec<String>,
    instrs: usize,
    label_n: usize,
    globals: HashMap<String, VarInfo>,
    data_next: usize,
    data_image: BTreeMap<usize, u32>,
    strings: Vec<(Vec<u8>, usize)>,
    funcs: HashMap<String, FuncSig>,
    scopes: Vec<HashMap<String, VarInfo>>,
    decl_sizes: Vec<usize>,
    decl_idx: usize,
    slot_next: usize,
    brk: Vec<String>,
    cont: Vec<String>,
    need_mul: bool,
    need_div: bool,
    need_stdio: bool,
    need_putstr: bool,
    need_putdec: bool,
    need_puthex: bool,
    stdout_cursor: usize,
    func_epilogue_label: Option<String>,
}

pub fn compile(prog: &Program, isa_text: &str, isa_name: &str) -> Result<(String, String), String> {
    let mut g = Gen {
        lines: Vec::new(),
        instrs: 0,
        label_n: 0,
        globals: HashMap::new(),
        data_next: DATA_BASE,
        data_image: BTreeMap::new(),
        strings: Vec::new(),
        funcs: HashMap::new(),
        scopes: Vec::new(),
        decl_sizes: Vec::new(),
        decl_idx: 0,
        slot_next: 0,
        brk: Vec::new(),
        cont: Vec::new(),
        need_mul: false,
        need_div: false,
        need_stdio: false,
        need_putstr: false,
        need_putdec: false,
        need_puthex: false,
        stdout_cursor: 0,
        func_epilogue_label: None,
    };

    for f in &prog.funcs {
        if g.funcs
            .insert(
                f.name.clone(),
                FuncSig { ret: f.ret.clone(), nparams: f.params.len() },
            )
            .is_some()
        {
            return Err(format!("函数重复定义: {}", f.name));
        }
    }
    if !g.funcs.contains_key("main") {
        return Err("缺少 main 函数".into());
    }

    for v in &prog.globals {
        let words = if v.len > 0 { v.len } else { 1 };
        let addr = g.data_next;
        g.data_next += words;
        let info = VarInfo {
            ty: v.ty.clone(),
            is_array: v.len > 0,
            len: v.len,
            loc: Loc::Global(addr),
        };
        if g.globals.insert(v.name.clone(), info).is_some() {
            return Err(format!("全局变量重复定义: {}", v.name));
        }
    }

    // 标准库输出（printf/puts/putchar）需要一个隐藏的全局"光标"变量，记录
    // 下一个字符要写入的 HDMI 屏幕地址。
    if program_uses_stdio(prog) {
        g.need_stdio = true;
        g.stdout_cursor = g.data_next;
        g.data_next += 1;
    }

    g.raw("; ============================================================");
    g.raw("; 由 ccliet 生成（Rust 前端 -> customasm 后端）");
    g.raw("; 内存布局: 代码 0x000-0x2FF | 全局数据 0x300- | 软件栈 0x3FF 向下");
    g.raw("; ============================================================");
    g.raw(&format!("; ---- 以下为内联 ISA 定义（来自 {}）----", isa_name));
    for line in isa_text.lines() {
        g.raw(line);
    }
    g.raw("; ---- ISA 定义结束 ----");
    g.raw("");
    g.emit("cpumode CFG_CPU, [CPU_COND_DIRECT | CPU_JUMP_BYTE]".into());
    // 启动填充：sd_boot 释放 CPU 后最前面几条指令的取指/写回不稳定
    // （实测 call 落在 word 2~4 时不跳，后移到 word 8 之后正常）。
    // 这里垫 8 条 "mov zr, 0"：只写恒零寄存器，不改变任何程序语义，
    // 也不占用任何通用寄存器，纯属把后续代码推过不稳定窗口。
    for i in 0..8u32 {
        g.emit(format!("mov zr, 0x{:X}", i));
    }
    g.raw("");
    g.label("_start");
    g.emit(format!("mov sp, 0x{:X}", STACK_TOP));
    for v in &prog.globals {
        if let Some(init) = &v.init {
            let info = g.globals.get(&v.name).unwrap().clone();
            if let Some(Init::Str(bytes)) = &v.init {
                if info.len <= bytes.len() {
                    return Err(format!("全局数组 {} 容量不足", v.name));
                }
            }
            g.gen_global_init(&info, init, &v.name)?;
        }
    }
    if g.need_stdio {
        g.load_imm("r2", g.stdout_cursor as u32);
        g.emit("store_32 zr, zr, r2".into());
    }
    g.emit("call [main]".into());
    g.label("_halt");
    g.emit("IF_JMP [_halt]".into());
    g.raw("");

    for f in &prog.funcs {
        g.gen_func(f)?;
    }

    if g.need_mul {
        g.emit_rt_mul();
    }
    if g.need_div {
        g.emit_rt_div();
    }
    if g.need_stdio {
        g.emit_rt_stdio();
    }

    // 数据镜像：字符串/常量全局初始化随 SD 镜像一起装入 DPB，无需运行时代码
    if !g.data_image.is_empty() {
        g.raw("; ---- 初始化数据段（随镜像装入 DPB）----");
        let entries: Vec<(usize, u32)> = g.data_image.iter().map(|(a, w)| (*a, *w)).collect();
        let mut prev: Option<usize> = None;
        for (addr, word) in entries {
            if prev.map_or(true, |p| p + 1 != addr) {
                g.raw(&format!("#addr 0x{:X}", addr * 4));
            }
            g.raw(&format!("    #d32 0x{:08X}", word));
            prev = Some(addr);
        }
        g.raw("");
    }

    if g.instrs > CODE_LIMIT {
        return Err(format!(
            "代码超出空间: 已用 {} 个字，上限 {} 个字（数据区从 0x{:X} 开始）",
            g.instrs, CODE_LIMIT, DATA_BASE
        ));
    }
    if g.data_next > STACK_MIN {
        return Err(format!(
            "全局数据/字符串超出空间: 已用到 0x{:X}，上限 0x{:X}（软件栈从 0x3FF 向下）",
            g.data_next, STACK_MIN
        ));
    }

    let summary = format!(
        "代码 {} 字（上限 {}）| 全局+字符串 0x{:X}-0x{:X} | 软件栈顶 0x{:X}",
        g.instrs,
        CODE_LIMIT,
        DATA_BASE,
        g.data_next,
        STACK_TOP
    );
    Ok((g.lines.join("\n") + "\n", summary))
}

impl Gen {
    // ---------- 输出原语 ----------
    fn emit(&mut self, s: String) {
        self.lines.push(format!("    {}", s));
        self.instrs += 1;
    }

    fn raw(&mut self, s: &str) {
        self.lines.push(s.to_string());
    }

    fn label(&mut self, s: &str) {
        self.lines.push(format!("{}:", s));
    }

    fn new_label(&mut self) -> String {
        self.label_n += 1;
        format!("_L{}", self.label_n)
    }

    // ---------- 立即数/搬移 ----------
    fn load_imm(&mut self, reg: &str, v: u32) {
        if v <= 0xFFFF {
            self.emit(format!("mov {}, 0x{:X}", reg, v));
        } else if (v & 0xFFFF) == 0 {
            self.emit(format!("mov {}, 0x{:X}", reg, v >> 16));
            self.emit(format!("lsl {}, {}, [16]", reg, reg));
        } else {
            self.emit(format!("mov {}, 0x{:X}", reg, v >> 16));
            self.emit(format!("lsl {}, {}, [16]", reg, reg));
            self.emit(format!("or {}, {}, [0x{:X}]", reg, reg, v & 0xFFFF));
        }
    }

    fn mv(&mut self, dst: &str, src: &str) {
        self.emit(format!("add {}, {}, [0]", dst, src));
    }

    // ---------- 变量查找 ----------
    fn lookup(&self, name: &str) -> Result<VarInfo, String> {
        for sc in self.scopes.iter().rev() {
            if let Some(v) = sc.get(name) {
                return Ok(v.clone());
            }
        }
        if let Some(v) = self.globals.get(name) {
            return Ok(v.clone());
        }
        Err(format!("未定义的变量: {}", name))
    }

    fn expr_type(&self, e: &Expr) -> Type {
        match e {
            Expr::Num(_) | Expr::Sizeof(_) | Expr::SizeofExpr(_) => Type::Int,
            Expr::Str(_) => Type::Ptr(Box::new(Type::Char)),
            Expr::Var(n) => match self.lookup(n) {
                Ok(v) => {
                    if v.is_array {
                        Type::Ptr(Box::new(v.ty.clone()))
                    } else {
                        v.ty.clone()
                    }
                }
                Err(_) => Type::Int,
            },
            Expr::Index(b, _) => self.expr_type(b).deref(),
            Expr::Un(op, x) if op.as_str() == "*" => self.expr_type(x).deref(),
            Expr::Un(op, x) if op.as_str() == "&" => Type::Ptr(Box::new(self.expr_type(x))),
            Expr::Cast(t, _) => t.clone(),
            Expr::Call(n, _) => self
                .funcs
                .get(n)
                .map(|s| s.ret.clone())
                .unwrap_or(Type::Int),
            _ => Type::Int,
        }
    }

    // ---------- 地址计算（结果放 r2） ----------
    fn addr_of_var(&mut self, v: &VarInfo, elem: i64) {
        match v.loc {
            Loc::Global(a) => {
                let addr = (a as i64 + elem) as u32;
                self.load_imm("r2", addr);
            }
            Loc::Frame(off) => {
                let o = off - elem;
                if o >= 0 {
                    self.emit(format!("add r2, r13, [{}]", o));
                } else {
                    self.emit(format!("sub r2, r13, [{}]", -o));
                }
            }
        }
    }

    fn base_ptr(&mut self, base: &Expr) -> Result<(), String> {
        if let Expr::Var(name) = base {
            let v = self.lookup(name)?;
            self.addr_of_var(&v, 0);
            if v.is_array {
                // 数组：元素 0 的地址就是基地址
                return Ok(());
            }
            // 指针变量：要取它保存的指针值，而不是变量自身的地址
            self.load_from_r2(&v.ty);
            self.mv("r2", "r1");
            return Ok(());
        }
        self.eval(base)?;
        self.mv("r2", "r1");
        Ok(())
    }

    fn addr_of(&mut self, e: &Expr) -> Result<(), String> {
        match e {
            Expr::Var(name) => {
                let v = self.lookup(name)?;
                self.addr_of_var(&v, 0);
                Ok(())
            }
            Expr::Index(base, idx) => {
                // 仅数组下标允许按常量折叠成固定偏移
                if let (Expr::Var(name), Expr::Num(n)) = (&**base, &**idx) {
                    let v = self.lookup(name)?;
                    if v.is_array {
                        self.addr_of_var(&v, *n);
                        return Ok(());
                    }
                }
                self.base_ptr(base)?;
                self.emit("push r2".into());
                self.eval(idx)?;
                self.emit("pop r2".into());
                self.emit("add r2, r2, r1".into());
                Ok(())
            }
            Expr::Un(op, x) if op.as_str() == "*" => {
                self.eval(x)?;
                self.mv("r2", "r1");
                Ok(())
            }
            Expr::Cast(_, x) => self.addr_of(x),
            Expr::Str(bytes) => {
                let a = self.string_addr(bytes);
                self.load_imm("r2", a as u32);
                Ok(())
            }
            _ => Err("该表达式不可取地址".into()),
        }
    }

    fn store_to_r2(&mut self, ty: &Type) {
        if ty.is_char() {
            self.emit("store_8 zr, r1, r2".into());
        } else {
            self.emit("store_32 zr, r1, r2".into());
        }
    }

    fn load_from_r2(&mut self, ty: &Type) {
        if ty.is_char() {
            self.emit("load_8 r1, r2".into());
        } else {
            self.emit("load_32 r1, r2".into());
        }
    }

    // ---------- 字符串池（内容进数据镜像）----------
    fn string_addr(&mut self, bytes: &[u8]) -> usize {
        if let Some((_, a)) = self.strings.iter().find(|(b, _)| b.as_slice() == bytes) {
            return *a;
        }
        let a = self.data_next;
        self.data_next += bytes.len() + 1;
        for (i, b) in bytes.iter().enumerate() {
            self.data_image.insert(a + i, *b as u32);
        }
        self.data_image.insert(a + bytes.len(), 0);
        self.strings.push((bytes.to_vec(), a));
        a
    }

    // ---------- 初始化器 ----------
    // 全局：能静态求值的直接写进数据镜像；否则在 _start 里跑运行时代码。
    fn gen_global_init(&mut self, v: &VarInfo, init: &Init, name: &str) -> Result<(), String> {
        let base = match v.loc {
            Loc::Global(a) => a,
            _ => return Err("内部错误: 全局变量地址无效".into()),
        };
        match init {
            Init::Expr(e) => {
                if let Some(word) = self.const_eval(e) {
                    self.data_image.insert(base, word);
                } else {
                    self.eval(e)?;
                    self.addr_of_var(v, 0);
                    self.store_to_r2(&v.ty);
                }
            }
            Init::Str(bytes) => {
                if bytes.len() + 1 > v.len {
                    return Err(format!("数组 {} 容量不足，需要 {} 个字", name, bytes.len() + 1));
                }
                for (i, b) in bytes.iter().enumerate() {
                    self.data_image.insert(base + i, *b as u32);
                }
                self.data_image.insert(base + bytes.len(), 0);
            }
            Init::List(items) => {
                let mut all_const = true;
                let mut words = Vec::new();
                for e in items {
                    match self.const_eval(e) {
                        Some(w) => words.push(w),
                        None => {
                            all_const = false;
                            break;
                        }
                    }
                }
                if all_const {
                    for (i, w) in words.iter().enumerate() {
                        self.data_image.insert(base + i, *w);
                    }
                } else {
                    for (i, e) in items.iter().enumerate() {
                        self.eval(e)?;
                        self.addr_of_var(v, i as i64);
                        self.store_to_r2(&v.ty);
                    }
                }
            }
        }
        Ok(())
    }

    // 局部变量初始化必须在运行时做（位于帧内）
    fn gen_local_init(&mut self, v: &VarInfo, init: &Init) -> Result<(), String> {
        match init {
            Init::Expr(e) => {
                self.eval(e)?;
                self.addr_of_var(v, 0);
                self.store_to_r2(&v.ty);
            }
            Init::Str(bytes) => {
                for (i, b) in bytes.iter().enumerate() {
                    self.load_imm("r1", *b as u32);
                    self.addr_of_var(v, i as i64);
                    self.emit("store_8 zr, r1, r2".into());
                }
                self.load_imm("r1", 0);
                self.addr_of_var(v, bytes.len() as i64);
                self.emit("store_8 zr, r1, r2".into());
            }
            Init::List(items) => {
                for (i, e) in items.iter().enumerate() {
                    self.eval(e)?;
                    self.addr_of_var(v, i as i64);
                    self.store_to_r2(&v.ty);
                }
            }
        }
        Ok(())
    }

    // 编译期常量求值（仅用于全局初始化）
    fn const_eval(&mut self, e: &Expr) -> Option<u32> {
        match e {
            Expr::Num(n) => Some(*n as u32),
            Expr::Str(bytes) => Some(self.string_addr(bytes) as u32),
            Expr::Sizeof(ty) => Some(ty.size_words() as u32),
            Expr::SizeofExpr(x) => Some(self.expr_type(x).size_words() as u32),
            Expr::Cast(_, x) => self.const_eval(x),
            Expr::Un(op, x) => {
                let v = self.const_eval(x)?;
                match op.as_str() {
                    "-" => Some(0u32.wrapping_sub(v)),
                    "~" => Some(!v),
                    "!" => Some(if v == 0 { 1 } else { 0 }),
                    _ => None,
                }
            }
            Expr::Bin(op, l, r) => {
                let a = self.const_eval(l)?;
                let b = self.const_eval(r)?;
                let v = match op.as_str() {
                    "+" => a.wrapping_add(b),
                    "-" => a.wrapping_sub(b),
                    "*" => a.wrapping_mul(b),
                    "/" => {
                        if b == 0 {
                            return None;
                        }
                        a / b
                    }
                    "%" => {
                        if b == 0 {
                            return None;
                        }
                        a % b
                    }
                    "&" => a & b,
                    "|" => a | b,
                    "^" => a ^ b,
                    "<<" => a << (b & 31),
                    ">>" => a >> (b & 31),
                    _ => return None,
                };
                Some(v)
            }
            _ => None,
        }
    }

    // ---------- 函数 ----------
    fn gen_func(&mut self, f: &Func) -> Result<(), String> {
        self.decl_sizes.clear();
        scan_decls(&f.body, &mut self.decl_sizes);
        let total: usize = self.decl_sizes.iter().sum();
        self.decl_idx = 0;
        self.slot_next = 0;
        self.scopes = vec![HashMap::new()];
        let n = f.params.len() as i64;
        for (i, (ty, name)) in f.params.iter().enumerate() {
            let info = VarInfo {
                ty: ty.clone(),
                is_array: false,
                len: 0,
                loc: Loc::Frame(n - 1 - (i as i64)),
            };
            self.scopes[0].insert(name.clone(), info);
        }
        let epilogue_label = self.new_label();
        self.func_epilogue_label = Some(epilogue_label.clone());
        self.raw(&format!("; ---- 函数 {} ----", f.name));
        self.label(&f.name);
        self.emit("push r13".into());
        self.emit("add r13, sp, [0]".into());
        if total > 0 {
            self.emit(format!("sub sp, sp, [{}]", total));
        }
        self.gen_stmt(&f.body)?;
        self.label(&epilogue_label);
        self.emit_epilogue();
        self.func_epilogue_label = None;
        self.raw("");
        Ok(())
    }

    fn emit_epilogue(&mut self) {
        self.emit("add sp, r13, [0]".into());
        self.emit("pop r13".into());
        self.emit("ret".into());
    }

    // ---------- 语句 ----------
    fn gen_stmt(&mut self, s: &Stmt) -> Result<(), String> {
        match s {
            Stmt::Block(v) => {
                self.scopes.push(HashMap::new());
                for st in v {
                    self.gen_stmt(st)?;
                }
                self.scopes.pop();
            }
            Stmt::Empty => {}
            Stmt::Decl(items) => {
                for (ty, name, len, init) in items {
                    let size = if *len > 0 { *len } else { 1 };
                    if self.decl_idx >= self.decl_sizes.len() {
                        return Err("内部错误: 局部变量槽位扫描不一致".into());
                    }
                    self.decl_idx += 1;
                    let slot = self.slot_next;
                    self.slot_next += size;
                    let info = VarInfo {
                        ty: ty.clone(),
                        is_array: *len > 0,
                        len: *len,
                        loc: Loc::Frame(-((slot as i64) + 1)),
                    };
                    if let Some(init) = init {
                        self.gen_local_init(&info, init)?;
                    }
                    self.scopes.last_mut().unwrap().insert(name.clone(), info);
                }
            }
            Stmt::Expr(e) => {
                self.eval(e)?;
            }
            Stmt::If(cond, then, els) => {
                let l_else = self.new_label();
                let l_end = self.new_label();
                if els.is_some() {
                    self.branch(cond, &l_else, false)?;
                } else {
                    self.branch(cond, &l_end, false)?;
                }
                self.gen_stmt(then)?;
                if let Some(e) = els {
                    self.emit(format!("IF_JMP [{}]", l_end));
                    self.label(&l_else);
                    self.gen_stmt(e)?;
                }
                self.label(&l_end);
            }
            Stmt::While(cond, body) => {
                let l_cond = self.new_label();
                let l_end = self.new_label();
                self.label(&l_cond);
                self.branch(cond, &l_end, false)?;
                self.brk.push(l_end.clone());
                self.cont.push(l_cond.clone());
                self.gen_stmt(body)?;
                self.brk.pop();
                self.cont.pop();
                self.emit(format!("IF_JMP [{}]", l_cond));
                self.label(&l_end);
            }
            Stmt::For(init, cond, step, body) => {
                self.scopes.push(HashMap::new());
                if let Some(i) = init {
                    self.gen_stmt(i)?;
                }
                let l_cond = self.new_label();
                let l_step = self.new_label();
                let l_end = self.new_label();
                self.label(&l_cond);
                if let Some(c) = cond {
                    self.branch(c, &l_end, false)?;
                }
                self.brk.push(l_end.clone());
                self.cont.push(l_step.clone());
                self.gen_stmt(body)?;
                self.brk.pop();
                self.cont.pop();
                self.label(&l_step);
                if let Some(st) = step {
                    self.eval(st)?;
                }
                self.emit(format!("IF_JMP [{}]", l_cond));
                self.label(&l_end);
                self.scopes.pop();
            }
            Stmt::Return(e) => {
                match e {
                    Some(e) => self.eval(e)?,
                    None => self.emit("mov r1, 0".into()),
                }
                let label = self.func_epilogue_label.clone().ok_or("return 不在函数内")?;
                self.emit(format!("IF_JMP [{}]", label));
            }
            Stmt::Break => match self.brk.last() {
                Some(l) => {
                    let l = l.clone();
                    self.emit(format!("IF_JMP [{}]", l));
                }
                None => return Err("break 不在循环内".into()),
            },
            Stmt::Continue => match self.cont.last() {
                Some(l) => {
                    let l = l.clone();
                    self.emit(format!("IF_JMP [{}]", l));
                }
                None => return Err("continue 不在循环内".into()),
            },
        }
        Ok(())
    }

    // 条件跳转：条件成立/不成立时跳到 target
    fn branch(&mut self, e: &Expr, target: &str, when_true: bool) -> Result<(), String> {
        if let Expr::Un(op, x) = e {
            if op.as_str() == "!" {
                return self.branch(x, target, !when_true);
            }
        }
        if let Expr::Bin(op, l, r) = e {
            if is_cmp(op) {
                self.eval(l)?;
                self.emit("push r1".into());
                self.eval(r)?;
                self.mv("r2", "r1");
                self.emit("pop r1".into());
                let m = cmp_macro(op, when_true);
                self.emit(format!("IF_{} r1, r2, [{}]", m, target));
                return Ok(());
            }
        }
        self.eval(e)?;
        self.emit("mov r2, 0".into());
        if when_true {
            self.emit(format!("IF_NE r1, r2, [{}]", target));
        } else {
            self.emit(format!("IF_EQ r1, r2, [{}]", target));
        }
        Ok(())
    }

    // ---------- 表达式（结果放 r1） ----------
    fn eval(&mut self, e: &Expr) -> Result<(), String> {
        match e {
            Expr::Num(n) => {
                self.load_imm("r1", *n as u32);
            }
            Expr::Str(bytes) => {
                let a = self.string_addr(bytes);
                self.load_imm("r1", a as u32);
            }
            Expr::Sizeof(ty) => {
                self.load_imm("r1", ty.size_words() as u32);
            }
            Expr::SizeofExpr(x) => {
                let ty = self.expr_type(x);
                self.load_imm("r1", ty.size_words() as u32);
            }
            Expr::Var(name) => {
                let v = self.lookup(name)?;
                self.addr_of_var(&v, 0);
                if v.is_array {
                    self.mv("r1", "r2");
                } else {
                    self.load_from_r2(&v.ty);
                }
            }
            Expr::Index(..) => {
                let ty = self.expr_type(e);
                self.addr_of(e)?;
                self.load_from_r2(&ty);
            }
            Expr::Un(op, x) if op.as_str() == "*" => {
                let ty = self.expr_type(e);
                self.addr_of(e)?;
                self.load_from_r2(&ty);
            }
            Expr::Cast(_, x) => {
                self.eval(x)?;
            }
            Expr::Assign(l, r) => {
                self.eval(r)?;
                self.emit("push r1".into());
                self.addr_of(l)?;
                self.emit("pop r1".into());
                let ty = self.expr_type(l);
                self.store_to_r2(&ty);
            }
            Expr::Compound(op, l, r) => {
                self.eval(l)?;
                self.emit("push r1".into());
                self.eval(r)?;
                self.mv("r2", "r1");
                self.emit("pop r1".into());
                self.binop(op)?;
                self.emit("push r1".into());
                self.addr_of(l)?;
                self.emit("pop r1".into());
                let ty = self.expr_type(l);
                self.store_to_r2(&ty);
            }
            Expr::Bin(op, l, r) => match op.as_str() {
                "&&" | "||" => {
                    let lt = self.new_label();
                    let lf = self.new_label();
                    let lz = self.new_label();
                    if op.as_str() == "&&" {
                        self.branch(l, &lf, false)?;
                        self.branch(r, &lf, false)?;
                    } else {
                        self.branch(l, &lt, true)?;
                        self.branch(r, &lt, true)?;
                    }
                    self.label(&lf);
                    self.emit("mov r1, 0".into());
                    self.emit(format!("IF_JMP [{}]", lz));
                    self.label(&lt);
                    self.emit("mov r1, 1".into());
                    self.label(&lz);
                }
                _ if is_cmp(op) => {
                    self.eval(l)?;
                    self.emit("push r1".into());
                    self.eval(r)?;
                    self.mv("r2", "r1");
                    self.emit("pop r1".into());
                    let lt = self.new_label();
                    let lz = self.new_label();
                    let m = cmp_macro(op, true);
                    self.emit(format!("IF_{} r1, r2, [{}]", m, lt));
                    self.emit("mov r1, 0".into());
                    self.emit(format!("IF_JMP [{}]", lz));
                    self.label(&lt);
                    self.emit("mov r1, 1".into());
                    self.label(&lz);
                }
                _ => {
                    self.eval(l)?;
                    self.emit("push r1".into());
                    self.eval(r)?;
                    self.mv("r2", "r1");
                    self.emit("pop r1".into());
                    self.binop(op)?;
                }
            },
            Expr::Un(op, x) => match op.as_str() {
                "-" => {
                    self.eval(x)?;
                    // neg 规则的 Argument_B 固定为 0，等于空操作；取反必须写成 0 - r1
                    self.emit("sub r1, zr, r1".into());
                }
                "~" => {
                    self.eval(x)?;
                    self.emit("not r1, r1".into());
                }
                "!" => {
                    self.eval(x)?;
                    self.emit("mov r2, 0".into());
                    let lt = self.new_label();
                    let lz = self.new_label();
                    self.emit(format!("IF_EQ r1, r2, [{}]", lt));
                    self.emit("mov r1, 0".into());
                    self.emit(format!("IF_JMP [{}]", lz));
                    self.label(&lt);
                    self.emit("mov r1, 1".into());
                    self.label(&lz);
                }
                "&" => {
                    self.addr_of(x)?;
                    self.mv("r1", "r2");
                }
                _ => return Err(format!("不支持的单元运算符: {}", op)),
            },
            Expr::Pre(op, x) => {
                let ty = self.expr_type(x);
                self.addr_of(x)?;
                self.emit("push r2".into());
                self.load_from_r2(&ty);
                if op.as_str() == "++" {
                    self.emit("add r1, r1, [1]".into());
                } else {
                    self.emit("sub r1, r1, [1]".into());
                }
                self.emit("pop r2".into());
                self.store_to_r2(&ty);
            }
            Expr::Post(op, x) => {
                let ty = self.expr_type(x);
                self.addr_of(x)?;
                self.emit("push r2".into());
                self.load_from_r2(&ty);
                if op.as_str() == "++" {
                    self.emit("add r1, r1, [1]".into());
                } else {
                    self.emit("sub r1, r1, [1]".into());
                }
                self.emit("pop r2".into());
                self.store_to_r2(&ty);
                if op.as_str() == "++" {
                    self.emit("sub r1, r1, [1]".into());
                } else {
                    self.emit("add r1, r1, [1]".into());
                }
            }
            Expr::Call(name, args) => {
                if self.try_intrinsic(name, args)? {
                    return Ok(());
                }
                let sig = match self.funcs.get(name) {
                    Some(s) => s.clone(),
                    None => return Err(format!("未定义的函数: {}", name)),
                };
                if sig.nparams != args.len() {
                    return Err(format!(
                        "函数 {} 需要 {} 个参数，实际 {} 个",
                        name,
                        sig.nparams,
                        args.len()
                    ));
                }
                for a in args {
                    self.eval(a)?;
                    self.emit("sub sp, sp, [1]".into());
                    self.emit("store_32 zr, r1, sp".into());
                }
                self.emit(format!("call [{}]", name));
                if !args.is_empty() {
                    self.emit(format!("add sp, sp, [{}]", args.len()));
                }
            }
        }
        Ok(())
    }

    fn binop(&mut self, op: &str) -> Result<(), String> {
        match op {
            "+" => self.emit("add r1, r1, r2".into()),
            "-" => self.emit("sub r1, r1, r2".into()),
            "&" => self.emit("and r1, r1, r2".into()),
            "|" => self.emit("or r1, r1, r2".into()),
            "^" => self.emit("xor r1, r1, r2".into()),
            "<<" => self.emit("lsl r1, r1, r2".into()),
            ">>" => self.emit("asr r1, r1, r2".into()),
            "*" => {
                self.need_mul = true;
                self.emit("call [_rt_mul]".into());
            }
            "/" => {
                self.need_div = true;
                self.emit("call [_rt_div]".into());
            }
            "%" => {
                self.need_div = true;
                self.emit("call [_rt_div]".into());
                self.mv("r1", "r2");
            }
            _ => return Err(format!("不支持的二元运算符: {}", op)),
        }
        Ok(())
    }

    // ---------- 内建函数：直接对应单条汇编 ----------
    fn try_intrinsic(&mut self, name: &str, args: &[Expr]) -> Result<bool, String> {
        match name {
            "__nop" => {
                check_args(name, args, 0)?;
                self.emit("nop".into());
            }
            "__halt" => {
                check_args(name, args, 0)?;
                let l = self.new_label();
                self.label(&l);
                self.emit(format!("IF_JMP [{}]", l));
            }
            "__outdio" => {
                check_args(name, args, 1)?;
                self.eval(&args[0])?;
                self.emit("outdio r1".into());
            }
            "__uart" => {
                check_args(name, args, 1)?;
                self.eval(&args[0])?;
                // sys_uart_tx r1 = 直接映射 UART 发送（opcode 1000，取 B_DBUS 低 8 位）
                self.emit("sys_uart_tx r1".into());
            }
            "__uart_get" => {
                check_args(name, args, 0)?;
                // sys_uart_rx r1 = 直接映射 UART 接收（opcode 1001，写回 Destination）
                self.emit("sys_uart_rx r1".into());
            }
            "__hdmi" => {
                check_args(name, args, 2)?;
                self.eval(&args[0])?;
                self.emit("push r1".into());
                self.eval(&args[1])?;
                self.emit("pop r2".into());
                self.emit("hdmi_str r2, r1".into());
            }
            "__clear_screen" => {
                check_args(name, args, 0)?;
                let l = self.new_label();
                self.emit("mov r2, 0".into());
                self.emit("mov r3, 0x20".into());
                self.emit("mov r4, 0x100".into());
                self.label(&l);
                self.emit("hdmi_str r2, r3".into());
                self.emit("add r2, r2, [1]".into());
                self.emit(format!("IF_LT r2, r4, [{}]", l));
            }
            "__delay" => {
                check_args(name, args, 1)?;
                self.eval(&args[0])?;
                self.emit("mov r3, 0".into());
                let l = self.new_label();
                let le = self.new_label();
                self.emit(format!("IF_EQ r1, r3, [{}]", le));
                self.label(&l);
                self.emit("sub r1, r1, [1]".into());
                self.emit(format!("IF_NE r1, r3, [{}]", l));
                self.label(&le);
            }
            "__cpumode" => {
                // CFG_CPU：__cpumode(0, 功能位)
                // 定时器：__cpumode(配置区, 通道号, 计数值)，配置区 4~11 对应 8 个区
                let a = const_of(args.first().ok_or("__cpumode 缺少配置区")?)?;
                let cfg = match a {
                    0 => "CFG_CPU",
                    4 => "CFG_TMR0_PER",
                    5 => "CFG_TMR0_DUTY",
                    6 => "CFG_TMR1_PER",
                    7 => "CFG_TMR1_DUTY",
                    8 => "CFG_TMR2_PER",
                    9 => "CFG_TMR2_DUTY",
                    10 => "CFG_TMR3_PER",
                    11 => "CFG_TMR3_DUTY",
                    12 => "CFG_TMR0_ISR",
                    13 => "CFG_TMR1_ISR",
                    14 => "CFG_TMR2_ISR",
                    15 => "CFG_TMR3_ISR",
                    _ => return Err(format!("__cpumode 不支持的配置区: {}", a)),
                };
                if a == 0 {
                    check_args(name, args, 2)?;
                    let b = const_of(&args[1])?;
                    self.emit(format!("cpumode {}, [{}]", cfg, b));
                } else {
                    check_args(name, args, 3)?;
                    let ch = const_of(&args[1])?;
                    let v = const_of(&args[2])?;
                    self.emit(format!("cpumode {}, {}, [{}]", cfg, ch, v));
                }
            }
            "__asm" => {
                check_args(name, args, 1)?;
                match &args[0] {
                    Expr::Str(bytes) => {
                        let text = String::from_utf8_lossy(bytes).to_string();
                        for line in text.split('\n') {
                            self.raw(line);
                            if !line.trim().is_empty() && !line.trim_start().starts_with(';') {
                                self.instrs += 1;
                            }
                        }
                    }
                    _ => return Err("__asm 需要字符串字面量".into()),
                }
            }
            "__poke" => {
                check_args(name, args, 2)?;
                self.eval(&args[0])?;
                self.emit("push r1".into());
                self.eval(&args[1])?;
                self.emit("pop r2".into());
                self.emit("store_32 zr, r1, r2".into());
            }
            "__peek" => {
                check_args(name, args, 1)?;
                self.eval(&args[0])?;
                self.mv("r2", "r1");
                self.emit("load_32 r1, r2".into());
            }
            "printf" => {
                self.intrinsic_printf(args)?;
            }
            "puts" => {
                check_args(name, args, 1)?;
                self.eval(&args[0])?;
                self.need_putstr = true;
                self.emit("call [_rt_putstr]".into());
                self.emit("mov r1, 0xA".into());
                self.emit("call [_rt_putchar]".into());
            }
            "putchar" => {
                check_args(name, args, 1)?;
                self.eval(&args[0])?;
                self.emit("call [_rt_putchar]".into());
            }
            _ => {
                if name.starts_with("__") {
                    return Err(format!("未知的内建函数: {}", name));
                }
                return Ok(false);
            }
        }
        Ok(true)
    }

    // ---------- 运行时辅助 ----------
    fn emit_rt_mul(&mut self) {
        self.raw("; ---- 运行时: 乘法 r1 = r1 * r2（破坏 r3/r4/r5）----");
        self.label("_rt_mul");
        self.emit("mov r3, 0".into());
        self.label("_rt_mul_loop");
        self.emit("mov r4, 0".into());
        self.emit("IF_EQ r2, r4, [_rt_mul_end]".into());
        self.emit("and r5, r2, [1]".into());
        self.emit("IF_EQ r5, r4, [_rt_mul_skip]".into());
        self.emit("add r3, r3, r1".into());
        self.label("_rt_mul_skip");
        self.emit("lsl r1, r1, [1]".into());
        self.emit("lsr r2, r2, [1]".into());
        self.emit("IF_JMP [_rt_mul_loop]".into());
        self.label("_rt_mul_end");
        self.mv("r1", "r3");
        self.emit("ret".into());
        self.raw("");
    }

    fn emit_rt_div(&mut self) {
        self.raw("; ---- 运行时: 除法 r1 = r1 / r2, r2 = 余数（破坏 r3-r6）----");
        self.label("_rt_div");
        self.emit("mov r3, 0".into());
        self.emit("mov r4, 0".into());
        self.emit("mov r5, 32".into());
        self.label("_rt_div_loop");
        self.emit("lsr r6, r1, [31]".into());
        self.emit("lsl r3, r3, [1]".into());
        self.emit("or r3, r3, r6".into());
        self.emit("lsl r1, r1, [1]".into());
        self.emit("lsl r4, r4, [1]".into());
        self.emit("IF_LT r3, r2, [_rt_div_skip]".into());
        self.emit("sub r3, r3, r2".into());
        self.emit("add r4, r4, [1]".into());
        self.label("_rt_div_skip");
        self.emit("sub r5, r5, [1]".into());
        self.emit("mov r6, 0".into());
        self.emit("IF_NE r5, r6, [_rt_div_loop]".into());
        self.mv("r1", "r4");
        self.mv("r2", "r3");
        self.emit("ret".into());
        self.raw("");
    }

    // ---------- 标准库：printf/puts/putchar 输出到 HDMI ----------
    // printf 编译期内建：格式字符串必须是字面量，按格式符逐个展开。
    fn intrinsic_printf(&mut self, args: &[Expr]) -> Result<(), String> {
        if args.is_empty() {
            return Err("printf 需要格式字符串".into());
        }
        let fmt = match &args[0] {
            Expr::Str(bytes) => bytes.clone(),
            _ => return Err("printf 的格式字符串必须是字符串字面量".into()),
        };
        let mut ai = 1usize; // 下一个待消费的变参下标
        let mut i = 0usize;
        while i < fmt.len() {
            let b = fmt[i];
            if b != b'%' {
                self.emit_char(b);
                i += 1;
                continue;
            }
            i += 1;
            if i >= fmt.len() {
                return Err("printf 格式串以 % 结尾".into());
            }
            let spec = fmt[i];
            i += 1;
            match spec {
                b'%' => self.emit_char(b'%'),
                b'c' => {
                    let a = args.get(ai).ok_or_else(|| "printf 参数不足".to_string())?;
                    ai += 1;
                    self.eval(a)?;
                    self.emit("call [_rt_putchar]".into());
                }
                b'd' | b'i' => {
                    let a = args.get(ai).ok_or_else(|| "printf 参数不足".to_string())?;
                    ai += 1;
                    self.eval(a)?;
                    self.need_putdec = true;
                    self.need_div = true;
                    self.emit("call [_rt_putdec]".into());
                }
                b'x' | b'X' => {
                    let a = args.get(ai).ok_or_else(|| "printf 参数不足".to_string())?;
                    ai += 1;
                    self.eval(a)?;
                    self.need_puthex = true;
                    self.emit("call [_rt_puthex]".into());
                }
                b's' => {
                    let a = args.get(ai).ok_or_else(|| "printf 参数不足".to_string())?;
                    ai += 1;
                    self.eval(a)?;
                    self.need_putstr = true;
                    self.emit("call [_rt_putstr]".into());
                }
                _ => return Err(format!("printf 不支持的格式符: %{}", spec as char)),
            }
        }
        if ai != args.len() {
            return Err(format!(
                "printf 参数个数不匹配: 格式串需要 {} 个，实际 {} 个",
                ai - 1,
                args.len() - 1
            ));
        }
        Ok(())
    }

    // 输出单个字符字面量到 HDMI
    fn emit_char(&mut self, b: u8) {
        self.emit(format!("mov r1, 0x{:X}", b));
        self.emit("call [_rt_putchar]".into());
    }

    // 生成标准输出运行时：_rt_putchar/_rt_putstr/_rt_putdec/_rt_puthex。
    // 约定：入口 r1 为参数；_rt_putchar 保留 r1，破坏 r2/r3；其余函数破坏 r1-r9。
    fn emit_rt_stdio(&mut self) {
        let cur = self.stdout_cursor as u32;
        self.raw("; ---- 运行时: 标准输出（printf/puts/putchar 映射到 HDMI）----");

        // _rt_putchar：把 r1 中的字符写到光标处并推进光标
        self.label("_rt_putchar");
        self.load_imm("r2", cur);
        self.emit("load_32 r3, r2".into());
        self.emit("hdmi_str r3, r1".into());
        self.emit("add r3, r3, [1]".into());
        self.emit("store_32 zr, r3, r2".into());
        self.emit("ret".into());

        if self.need_putstr {
            // _rt_putstr：输出 NUL 结尾字符串
            self.label("_rt_putstr");
            self.emit("mov r4, r1".into());
            self.label("_rt_putstr_loop");
            self.emit("load_8 r1, r4".into());
            self.emit("mov r2, 0".into());
            self.emit("IF_EQ r1, r2, [_rt_putstr_end]".into());
            self.emit("call [_rt_putchar]".into());
            self.emit("add r4, r4, [1]".into());
            self.emit("IF_JMP [_rt_putstr_loop]".into());
            self.label("_rt_putstr_end");
            self.emit("ret".into());
        }

        if self.need_putdec {
            // _rt_putdec：有符号十进制（依赖 _rt_div，用软件栈暂存各位）
            self.label("_rt_putdec");
            self.emit("mov r7, r1".into());
            self.emit("mov r8, 0".into());
            self.emit("IF_GE r7, r8, [_rt_putdec_pos]".into());
            self.emit("mov r1, 0x2D".into());
            self.emit("call [_rt_putchar]".into());
            self.emit("sub r7, zr, r7".into());
            self.label("_rt_putdec_pos");
            self.emit("mov r8, 0".into());
            self.emit("IF_NE r7, r8, [_rt_putdec_nz]".into());
            self.emit("mov r1, 0x30".into());
            self.emit("call [_rt_putchar]".into());
            self.emit("ret".into());
            self.label("_rt_putdec_nz");
            self.emit("mov r9, 0".into());
            self.label("_rt_putdec_push");
            self.emit("mov r1, r7".into());
            self.emit("mov r2, 10".into());
            self.emit("call [_rt_div]".into());
            self.emit("sub sp, sp, [1]".into());
            self.emit("store_32 zr, r2, sp".into());
            self.emit("add r9, r9, [1]".into());
            self.emit("mov r7, r1".into());
            self.emit("mov r8, 0".into());
            self.emit("IF_NE r7, r8, [_rt_putdec_push]".into());
            self.label("_rt_putdec_pop");
            self.emit("load_32 r1, sp".into());
            self.emit("add sp, sp, [1]".into());
            self.emit("add r1, r1, [0x30]".into());
            self.emit("call [_rt_putchar]".into());
            self.emit("sub r9, r9, [1]".into());
            self.emit("mov r8, 0".into());
            self.emit("IF_NE r9, r8, [_rt_putdec_pop]".into());
            self.emit("ret".into());
        }

        if self.need_puthex {
            // _rt_puthex：无符号十六进制（小写）
            self.label("_rt_puthex");
            self.emit("mov r7, r1".into());
            self.emit("mov r9, 0".into());
            self.label("_rt_puthex_push");
            self.emit("and r8, r7, [0xF]".into());
            self.emit("mov r1, 10".into());
            self.emit("IF_GE r8, r1, [_rt_puthex_alpha]".into());
            self.emit("mov r1, r8".into());
            self.emit("add r1, r1, [0x30]".into());
            self.emit("IF_JMP [_rt_puthex_store]".into());
            self.label("_rt_puthex_alpha");
            self.emit("mov r1, r8".into());
            self.emit("add r1, r1, [0x57]".into());
            self.label("_rt_puthex_store");
            self.emit("sub sp, sp, [1]".into());
            self.emit("store_32 zr, r1, sp".into());
            self.emit("add r9, r9, [1]".into());
            self.emit("lsr r7, r7, [4]".into());
            self.emit("mov r1, 0".into());
            self.emit("IF_NE r7, r1, [_rt_puthex_push]".into());
            self.label("_rt_puthex_pop");
            self.emit("load_32 r1, sp".into());
            self.emit("add sp, sp, [1]".into());
            self.emit("call [_rt_putchar]".into());
            self.emit("sub r9, r9, [1]".into());
            self.emit("mov r8, 0".into());
            self.emit("IF_NE r9, r8, [_rt_puthex_pop]".into());
            self.emit("ret".into());
        }
        self.raw("");
    }
}

fn check_args(name: &str, args: &[Expr], n: usize) -> Result<(), String> {
    if args.len() != n {
        return Err(format!("{} 需要 {} 个参数，实际 {} 个", name, n, args.len()));
    }
    Ok(())
}

fn const_of(e: &Expr) -> Result<i64, String> {
    match e {
        Expr::Num(v) => Ok(*v),
        _ => Err("需要编译期常量".into()),
    }
}

fn is_cmp(op: &str) -> bool {
    matches!(op, "==" | "!=" | "<" | "<=" | ">" | ">=")
}

// 比较条件 -> IF_ 宏名（when_true 为假时取反）
fn cmp_macro(op: &str, when_true: bool) -> &'static str {
    match (op, when_true) {
        ("==", true) | ("!=", false) => "EQ",
        ("==", false) | ("!=", true) => "NE",
        ("<", true) | (">=", false) => "LT",
        ("<", false) | (">=", true) => "GE",
        ("<=", true) | (">", false) => "LE",
        ("<=", false) | (">", true) => "GT",
        _ => "NE",
    }
}

// 预扫描局部声明，按与 gen_stmt 完全一致的顺序收集每个声明的字数
fn scan_decls(s: &Stmt, out: &mut Vec<usize>) {
    match s {
        Stmt::Block(v) => {
            for st in v {
                scan_decls(st, out);
            }
        }
        Stmt::Decl(items) => {
            for (_, _, len, _) in items {
                out.push(if *len > 0 { *len } else { 1 });
            }
        }
        Stmt::If(_, a, b) => {
            scan_decls(a, out);
            if let Some(b) = b {
                scan_decls(b, out);
            }
        }
        Stmt::While(_, b) => scan_decls(b, out),
        Stmt::For(i, _, _, b) => {
            if let Some(i) = i {
                scan_decls(i, out);
            }
            scan_decls(b, out);
        }
        _ => {}
    }
}

// ---------- 标准输出（stdio）使用检测 ----------
fn is_stdio_fn(name: &str) -> bool {
    matches!(name, "printf" | "puts" | "putchar")
}

// 检测整个程序是否使用了标准输出函数，决定是否生成 stdio 运行时与光标变量
fn program_uses_stdio(prog: &Program) -> bool {
    for v in &prog.globals {
        if let Some(init) = &v.init {
            if init_uses_stdio(init) {
                return true;
            }
        }
    }
    prog.funcs.iter().any(|f| stmt_uses_stdio(&f.body))
}

fn init_uses_stdio(init: &Init) -> bool {
    match init {
        Init::Expr(e) => expr_uses_stdio(e),
        Init::List(items) => items.iter().any(expr_uses_stdio),
        Init::Str(_) => false,
    }
}

fn expr_uses_stdio(e: &Expr) -> bool {
    match e {
        Expr::Call(n, args) => is_stdio_fn(n) || args.iter().any(expr_uses_stdio),
        Expr::Bin(_, l, r) => expr_uses_stdio(l) || expr_uses_stdio(r),
        Expr::Assign(l, r) => expr_uses_stdio(l) || expr_uses_stdio(r),
        Expr::Compound(_, l, r) => expr_uses_stdio(l) || expr_uses_stdio(r),
        Expr::Un(_, x) => expr_uses_stdio(x),
        Expr::Pre(_, x) => expr_uses_stdio(x),
        Expr::Post(_, x) => expr_uses_stdio(x),
        Expr::Cast(_, x) => expr_uses_stdio(x),
        Expr::Index(b, i) => expr_uses_stdio(b) || expr_uses_stdio(i),
        Expr::SizeofExpr(x) => expr_uses_stdio(x),
        _ => false,
    }
}

fn stmt_uses_stdio(s: &Stmt) -> bool {
    match s {
        Stmt::Block(v) => v.iter().any(stmt_uses_stdio),
        Stmt::Decl(items) => items
            .iter()
            .any(|(_, _, _, init)| init.as_ref().map(init_uses_stdio).unwrap_or(false)),
        Stmt::Expr(e) => expr_uses_stdio(e),
        Stmt::If(c, a, b) => {
            expr_uses_stdio(c)
                || stmt_uses_stdio(a)
                || b.as_deref().map(stmt_uses_stdio).unwrap_or(false)
        }
        Stmt::While(c, b) => expr_uses_stdio(c) || stmt_uses_stdio(b),
        Stmt::For(i, c, st, b) => {
            i.as_deref().map(stmt_uses_stdio).unwrap_or(false)
                || c.as_ref().map(expr_uses_stdio).unwrap_or(false)
                || st.as_ref().map(expr_uses_stdio).unwrap_or(false)
                || stmt_uses_stdio(b)
        }
        Stmt::Return(e) => e.as_ref().map(expr_uses_stdio).unwrap_or(false),
        _ => false,
    }
}