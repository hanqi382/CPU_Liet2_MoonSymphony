// C 子集的类型与 AST 定义。
// 类型只用于决定内存访问宽度（char 用 byte 存取，其余用 word）。

#[derive(Clone, Debug, PartialEq)]
pub enum Type {
    Int,
    Char,
    Void,
    Ptr(Box<Type>),
}

impl Type {
    // 本机内存按"字"寻址，char/int/指针 都占 1 个字。
    pub fn size_words(&self) -> i64 {
        match self {
            Type::Void => 0,
            _ => 1,
        }
    }

    pub fn is_char(&self) -> bool {
        matches!(self, Type::Char)
    }

    pub fn deref(&self) -> Type {
        match self {
            Type::Ptr(t) => (**t).clone(),
            _ => Type::Int,
        }
    }
}

#[derive(Clone, Debug)]
pub enum Init {
    Expr(Expr),
    Str(Vec<u8>),
    List(Vec<Expr>),
}

#[derive(Clone, Debug)]
pub enum Expr {
    Num(i64),
    Str(Vec<u8>),
    Var(String),
    Bin(String, Box<Expr>, Box<Expr>),
    Assign(Box<Expr>, Box<Expr>),
    Compound(String, Box<Expr>, Box<Expr>),
    Un(String, Box<Expr>),
    Pre(String, Box<Expr>),
    Post(String, Box<Expr>),
    Call(String, Vec<Expr>),
    Index(Box<Expr>, Box<Expr>),
    Cast(Type, Box<Expr>),
    Sizeof(Type),
    SizeofExpr(Box<Expr>),
}

#[derive(Clone, Debug)]
pub enum Stmt {
    Block(Vec<Stmt>),
    Decl(Vec<(Type, String, usize, Option<Init>)>),
    Expr(Expr),
    If(Expr, Box<Stmt>, Option<Box<Stmt>>),
    While(Expr, Box<Stmt>),
    For(Option<Box<Stmt>>, Option<Expr>, Option<Expr>, Box<Stmt>),
    Return(Option<Expr>),
    Break,
    Continue,
    Empty,
}

#[derive(Clone, Debug)]
pub struct Func {
    pub name: String,
    pub ret: Type,
    pub params: Vec<(Type, String)>,
    pub body: Stmt,
}

#[derive(Clone, Debug)]
pub struct GlobalVar {
    pub ty: Type,
    pub name: String,
    pub len: usize, // 0 表示标量，>0 表示数组元素个数
    pub init: Option<Init>,
}

#[derive(Clone, Debug)]
pub struct Program {
    pub globals: Vec<GlobalVar>,
    pub funcs: Vec<Func>,
}
