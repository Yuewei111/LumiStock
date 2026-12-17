"""
运行 sql/ 目录下的 SQL 文件，逐条执行并打印每条查询的结果。

用法（在项目根目录）：
    python analysis/run_sql.py sql/00_load_raw.sql

说明：
- 使用内存数据库，每个 SQL 文件自己从 parquet 读数据，文件之间不共享表，
  这样每个文件都能单独运行、单独检查。
- 工作目录会切换到项目根目录，所以 SQL 里的相对路径（如 data/raw/...）总是有效的。
"""

import os
import sys
import time
from pathlib import Path

import duckdb

PROJECT_ROOT = Path(__file__).resolve().parent.parent


def leading_comment(statement_text: str) -> str:
    """取语句开头的注释行（DuckDB 拆分语句时会把前面的注释一起带上），用作输出标题。"""
    comment_lines = []
    for line in statement_text.strip().splitlines():
        stripped = line.strip()

        # 空行把注释分成几段，只保留紧挨着 SQL 的最后一段（跳过章节分隔线那段）
        if stripped == "":
            comment_lines = []
            continue
        if not stripped.startswith("--"):
            break
        comment_lines.append(stripped.lstrip("-").strip())

    return " / ".join(line for line in comment_lines if line)


def run_sql_file(sql_path: Path) -> None:
    sql_text = sql_path.read_text(encoding="utf-8")
    connection = duckdb.connect()
    statements = duckdb.extract_statements(sql_text)

    print(f"Running {sql_path} ({len(statements)} statements)\n")
    start_time = time.time()

    for statement in statements:
        result = connection.sql(statement.query)

        # 只有 SELECT / DESCRIBE 这类查询有结果要打印；CREATE、COPY 等返回 None
        if result is None:
            continue

        title = leading_comment(statement.query)
        if title:
            print(f"== {title}")
        result.show(max_rows=60, max_width=200)
        print()

    elapsed = time.time() - start_time
    print(f"Done in {elapsed:.1f}s")


def main() -> None:
    if len(sys.argv) != 2:
        print("Usage: python analysis/run_sql.py <path/to/file.sql>")
        sys.exit(1)

    sql_path = Path(sys.argv[1]).resolve()
    os.chdir(PROJECT_ROOT)
    (PROJECT_ROOT / "data" / "processed").mkdir(parents=True, exist_ok=True)
    run_sql_file(sql_path)


if __name__ == "__main__":
    main()
