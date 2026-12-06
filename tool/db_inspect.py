"""只读检查桌面版数据库里的登录凭据是否齐全（不打印任何密钥内容）。"""

import os
import sqlite3

db = os.path.join(os.environ["APPDATA"], "ashshay", "TiebaFrosted", "tieba_frosted.db")
con = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
con.row_factory = sqlite3.Row

print("tables:", sorted(r[0] for r in con.execute(
    "select name from sqlite_master where type='table'")))

rows = list(con.execute("select * from accounts order by updated_at desc"))
print(f"accounts: {len(rows)}")
for row in rows:
    keys = row.keys()
    print(
        "  uid={uid} name={name!r} name_show={ns!r} "
        "bduss_len={b} stoken_len={s} tbs_len={t} cookie_len={c} zid={z!r}".format(
            uid=row["uid"],
            name=row["name"][:12],
            ns=row["name_show"][:12],
            b=len(row["bduss"] or ""),
            s=len(row["stoken"] or ""),
            t=len(row["tbs"] or ""),
            c=len(row["cookie"] or ""),
            z=row["zid"] if "zid" in keys else "",
        )
    )

print("blocks:", con.execute("select count(*) from blocks").fetchone()[0])
print("history:", con.execute("select count(*) from history").fetchone()[0])
con.close()
