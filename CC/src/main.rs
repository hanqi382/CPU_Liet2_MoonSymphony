// ccliet —— CPU_Liet2 的 C 编译器前端/后端驱动。
//
// 用法:
//   ccliet hello.c                 生成 hello.asm
//   ccliet hello.c -o build/h.asm   指定输出
//   ccliet hello.c --bin           再调用 customasm 生成 .bin
//   ccliet hello.c --isa ASM/text.isa  指定 ISA 定义文件

mod ast;
mod codegen;
mod lexer;
mod parser;

use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

fn main() {
    if let Err(e) = run() {
        eprintln!("错误: {}", e);
        std::process::exit(1);
    }
}

fn run() -> Result<(), String> {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() || args.iter().any(|a| a == "-h" || a == "--help") {
        print_usage();
        return Ok(());
    }

    let mut input: Option<String> = None;
    let mut output: Option<String> = None;
    let mut want_bin = false;
    let mut isa: Option<String> = None;

    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "-o" | "--output" => {
                i += 1;
                output = Some(
                    args.get(i)
                        .ok_or(" -o 后缺少文件名")?
                        .clone(),
                );
            }
            "--bin" => want_bin = true,
            "-S" | "--asm-only" => want_bin = false,
            "--isa" => {
                i += 1;
                isa = Some(args.get(i).ok_or(" --isa 后缺少路径")?.clone());
            }
            other => {
                if other.starts_with('-') {
                    return Err(format!("未知选项: {}", other));
                }
                if input.is_none() {
                    input = Some(other.to_string());
                } else {
                    return Err("只能指定一个源文件".into());
                }
            }
        }
        i += 1;
    }

    let input = input.ok_or("缺少源文件")?;
    let src = fs::read_to_string(&input).map_err(|e| format!("读取 {} 失败: {}", input, e))?;

    let out_asm = output.unwrap_or_else(|| replace_ext(&input, "asm"));
    let isa_path = match &isa {
        Some(p) => PathBuf::from(p),
        None => find_isa(&out_asm).ok_or(
            "找不到 text.isa，请用 --isa 指定（例如 --isa ../ASM/text.isa）",
        )?,
    };
    let isa_text = fs::read_to_string(&isa_path)
        .map_err(|e| format!("读取 ISA 定义 {} 失败: {}", isa_path.display(), e))?;

    let toks = lexer::lex(&src)?;
    let prog = parser::parse(toks)?;
    let (asm, summary) = codegen::compile(&prog, &isa_text, &isa_path.display().to_string())?;

    if let Some(dir) = Path::new(&out_asm).parent() {
        if !dir.as_os_str().is_empty() {
            fs::create_dir_all(dir).map_err(|e| format!("创建目录失败: {}", e))?;
        }
    }
    fs::write(&out_asm, asm).map_err(|e| format!("写入 {} 失败: {}", out_asm, e))?;
    println!("已生成 {}", out_asm);
    println!("  {}", summary);

    if want_bin {
        let out_bin = replace_ext(&out_asm, "bin");
        let st = Command::new("customasm")
            .arg(&out_asm)
            .arg("-f")
            .arg("binary")
            .arg("-o")
            .arg(&out_bin)
            .status()
            .map_err(|e| format!("调用 customasm 失败（请确认在 PATH 中）: {}", e))?;
        if !st.success() {
            return Err("customasm 汇编失败".into());
        }
        let sz = fs::metadata(&out_bin).map(|m| m.len()).unwrap_or(0);
        println!("已生成 {}（{} 字节）", out_bin, sz);
    }
    Ok(())
}

fn print_usage() {
    println!("ccliet —— CPU_Liet2 C 编译器（输出 customasm 汇编）");
    println!("用法: ccliet <源文件.c> [选项]");
    println!("  -o <文件>     指定输出 .asm 路径");
    println!("  --bin         再调用 customasm 生成 .bin");
    println!("  --isa <路径>  指定 ISA 定义（默认 text.isa）");
    println!("  -S            只生成汇编（默认行为）");
}

fn replace_ext(path: &str, ext: &str) -> String {
    let p = PathBuf::from(path);
    p.with_extension(ext).to_string_lossy().to_string()
}

// 查找 ISA 定义：优先输出目录/当前目录逐级向上的 ASM/text.isa。
fn find_isa(out_asm: &str) -> Option<PathBuf> {
    let out_dir = Path::new(out_asm)
        .parent()
        .map(|p| p.to_path_buf())
        .filter(|p| !p.as_os_str().is_empty());
    if let Some(d) = out_dir {
        if let Some(p) = find_isa_up(&d) {
            return Some(p);
        }
    }
    find_isa_up(&env::current_dir().unwrap_or_default())
}

fn strip_verbatim(p: &Path) -> PathBuf {
    match p.to_string_lossy().strip_prefix(r"\\?\") {
        Some(s) => PathBuf::from(s.to_string()),
        None => p.to_path_buf(),
    }
}

fn find_isa_up(start: &Path) -> Option<PathBuf> {
    let mut cur = if start.as_os_str().is_empty() {
        env::current_dir().ok()?
    } else {
        std::path::absolute(start).unwrap_or_else(|_| start.to_path_buf())
    };
    cur = strip_verbatim(&cur);
    loop {
        for cand in [cur.join("text.isa"), cur.join("ASM").join("text.isa")] {
            if cand.is_file() {
                return Some(cand);
            }
        }
        if !cur.pop() {
            return None;
        }
    }
}
