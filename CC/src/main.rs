// ccliet —— CPU_Liet2 的 C 编译器前端/后端驱动。
//
// 用法:
//   ccliet hello.c                 生成 build/hello.asm + build/hello.bin
//   ccliet hello.c -o build/h.asm   指定输出
//   ccliet hello.c -S              只生成汇编，不调用 customasm
//   ccliet hello.c -I include      追加头文件搜索目录
//   ccliet hello.c --isa ASM/text.isa  指定 ISA 定义文件
//   ccliet hello.c --runtime lietlib/Src/liet_core.asm  追加 runtime 汇编
//
// 默认行为：输出到源文件同目录的 build/ 子目录，并自动调用 customasm
// 生成 .bin，同时把烧录脚本 sd_flash.py 拷贝到 build/ 目录。

mod ast;
mod codegen;
mod lexer;
mod parser;
mod preprocessor;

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
    let mut want_bin = true; // 默认生成 bin（自动调用 customasm）
    let mut isa: Option<String> = None;
    let mut include_dirs: Vec<PathBuf> = Vec::new();
    let mut runtime_files: Vec<PathBuf> = Vec::new();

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
            "--runtime" | "--link" => {
                i += 1;
                runtime_files.push(PathBuf::from(
                    args.get(i).ok_or(" --runtime 后缺少路径")?.clone(),
                ));
            }
            "-I" => {
                i += 1;
                include_dirs.push(PathBuf::from(
                    args.get(i).ok_or(" -I 后缺少目录")?.clone(),
                ));
            }
            other => {
                if let Some(dir) = other.strip_prefix("-I") {
                    if !dir.is_empty() {
                        include_dirs.push(PathBuf::from(dir));
                    } else {
                        return Err(" -I 后缺少目录".into());
                    }
                } else if other.starts_with('-') {
                    return Err(format!("未知选项: {}", other));
                } else if input.is_none() {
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

    // #include 预处理（相对当前文件目录 + -I 搜索目录）
    let src_path = PathBuf::from(&input);
    let src = preprocessor::preprocess(&src, &src_path, &include_dirs)?;

    // 默认输出到源文件同目录的 build/ 子目录
    let src_dir = src_path
        .parent()
        .map(|p| p.to_path_buf())
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| PathBuf::from("."));
    let stem = src_path
        .file_stem()
        .map(|s| s.to_string_lossy().to_string())
        .unwrap_or_else(|| "out".to_string());
    let out_asm = match &output {
        Some(p) => PathBuf::from(p),
        None => src_dir.join("build").join(format!("{}.asm", stem)),
    };
    let out_asm = out_asm.to_string_lossy().to_string();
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
    let asm = append_runtime(asm, &runtime_files)?;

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

    // 拷贝烧录脚本 sd_flash.py 到 build 目录（从源文件目录向上查找）
    copy_sd_flash(&src_dir);

    Ok(())
}

fn print_usage() {
    println!("ccliet —— CPU_Liet2 C 编译器（输出 customasm 汇编 + bin）");
    println!("用法: ccliet <源文件.c> [选项]");
    println!("  -o <文件>     指定输出 .asm 路径");
    println!("  -I <目录>     追加 #include 头文件搜索目录（可多次）");
    println!("  --isa <路径>  指定 ISA 定义（默认 text.isa）");
    println!("  --runtime <文件> 追加 runtime 汇编到产物末尾（可多次）");
    println!("  -S            只生成汇编，不调用 customasm（默认会生成 bin）");
    println!("默认输出到 <源文件目录>/build/ 下的 .asm/.bin，并拷贝 sd_flash.py");
}

// 从 src_dir 向上查找 sd_flash.py，找到后拷贝到 src_dir/build/。
fn copy_sd_flash(src_dir: &Path) {
    let Some(script) = find_up_file(src_dir, "sd_flash.py") else {
        return; // 没找到烧录脚本，静默跳过
    };
    let out_dir = src_dir.join("build");
    if let Err(e) = fs::create_dir_all(&out_dir) {
        eprintln!("警告: 创建 build 目录失败: {}", e);
        return;
    }
    let dst = out_dir.join("sd_flash.py");
    match fs::copy(&script, &dst) {
        Ok(_) => println!("已拷贝烧录脚本 {}", dst.display()),
        Err(e) => eprintln!("警告: 拷贝 sd_flash.py 失败: {}", e),
    }
}

// 从 start 目录逐级向上查找指定文件名。
fn find_up_file(start: &Path, name: &str) -> Option<PathBuf> {
    let mut cur = std::path::absolute(start).unwrap_or_else(|_| start.to_path_buf());
    cur = strip_verbatim(&cur);
    if cur.is_file() {
        cur = cur.parent()?.to_path_buf();
    }
    loop {
        let cand = cur.join(name);
        if cand.is_file() {
            return Some(cand);
        }
        if !cur.pop() {
            return None;
        }
    }
}

fn append_runtime(mut asm: String, files: &[PathBuf]) -> Result<String, String> {
    for f in files {
        let text = fs::read_to_string(f)
            .map_err(|e| format!("读取 runtime 汇编 {} 失败: {}", f.display(), e))?;
        asm.push_str(&format!("\n; ---- runtime: {} ----\n", f.display()));
        asm.push_str(text.trim_end());
        asm.push('\n');
    }
    Ok(asm)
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