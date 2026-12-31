"""Execute the actual SQL templates in SQLite; private staging only."""
import re
import sqlite3
from pathlib import Path

source = Path("resources/gsa/server/bus_derived_stage_store.lua").read_text()
sql = dict(re.findall(r"local (\w+)=\[\[(.*?)\]\]", source, flags=re.S))
db = sqlite3.connect(":memory:")
db.execute(sql["schema"])
def run(name, *args):
    return db.execute(sql[name], args)
def begin(scope, stage):
    return run("begin_sql", scope, stage).rowcount
def append(scope, stage, i, sample, data, sha):
    return run("append_sql", scope, stage, i, sample, data, sha,
               scope, stage, scope, stage, i).rowcount
def seal(scope, stage, n, data, sha):
    return run("seal_sql", data, sha, scope, stage, scope, stage, n,
               scope, stage, n).rowcount
s, t = "a/assignment", "candidate"
other = "b/assignment"
assert begin(s, t) == 1 and begin(s, t) == 0 and begin(other, t) == 1
assert append(s, t, 2, "two", "002", "22") == 0
assert append(s, t, 1, "one", "001", "11") == 1
assert append(s, t, 1, "one", "altered", "33") == 0
assert append(s, t, 2, "one", "duplicate", "33") == 0
assert run("read_sql", s, t, 1).fetchone() == ("i:one", "p:001", "h:11")
assert run("read_sql", other, t, 1).fetchone() is None
assert seal(s, t, 2, "manifest", "99") == 0
assert append(s, t, 2, "two", "002", "22") == 1
assert seal(s, t, 2, "manifest", "99") == 1
assert seal(s, t, 2, "changed", "98") == 0
assert append(s, t, 3, "three", "003", "33") == 0
assert run("read_sql", s, t, 0).fetchone() == ("i:", "p:manifest", "h:99")
assert run("discard_sql", s, t).rowcount == 3
assert run("count_sql", s, t).fetchone() == (0,)
assert run("count_sql", other, t).fetchone() == (1,)
assert append(s, t, 1, "one", "001", "11") == 0
print("GSA_MTA_BUS_DERIVED_PRIVATE_STAGE_SQL_PASS 8")

# Reserved preview namespace only. Keep all other stages, including lookalikes.
preview="preview-"+"a"*64
assert begin(s,preview)==1 and begin(other,preview)==1
assert append(s,preview,1,"p","pixels","digest")==1
assert seal(s,preview,1,"manifest","digest")==1
survivors=["publish-"+"a"*64,"preview-"+"A"*64,"preview-"+"a"*63,"preview-"+"g"*64,"preview-"+"a"*65]
for v in survivors: assert begin(s,v)==1
# Two rows in sealed scope plus one sentinel in other scope.
assert run("count_preview_sql").fetchone()==(3,)
assert run("sweep_preview_sql").rowcount==3
assert run("count_preview_sql").fetchone()==(0,)
for v in survivors: assert run("count_sql",s,v).fetchone()==(1,)
assert run("count_sql",other,t).fetchone()==(1,)
print("GSA_MTA_BUS_PREVIEW_STARTUP_RECOVERY_SQL_PASS 6")
