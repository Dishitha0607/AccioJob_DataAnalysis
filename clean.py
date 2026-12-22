"""Clean orders.csv and print what each step changed. Usage: python clean.py"""
import pathlib, duckdb

con = duckdb.connect("zippto.duckdb")
con.execute(pathlib.Path(__file__).with_name("clean.sql").read_text())

def show(title, sql):
    print(f"\n== {title}")
    con.sql(sql).show(max_rows=60)

show("row counts", "select (select count(*) from raw) raw, (select count(*) from dedup) deduped, (select count(*) from orders_clean) clean")
show("duplicate rows removed", "select (select count(*) from typed) - (select count(*) from dedup) n")
show("exact duplicate raw rows", "select (select count(*) from raw) - (select count(*) from (select distinct * from raw)) n")
show("UTC rows by source", "select source_system, created_at like '%Z' utc, count(*) n from raw group by all order by all")
show("city spellings", "select '[' || city || ']' raw_city, count(*) n from raw group by 1 order by 1")
show("status values", "select status, count(*) n, count(*) filter (order_id like '%-R') with_R, min(gmv::double) min_gmv from raw group by 1")
show("test rows", "select is_test, count(*) n from raw group by 1")
show("conflicting duplicates", "select count(*) n from (select order_id, status from typed group by all having count(distinct (created_ist, gmv, customer_id)) > 1)")
show("refunds without a delivered order", "select count(*) n from refunds where order_id not in (select order_id from orders_clean)")
show("date range (IST)", "select min(created_ist), max(created_ist) from orders_clean")
show("clean cities", "select city, count(*) n from orders_clean group by 1 order by 1")
show("duplicates that still differ after cleaning (expect 0)", "select (select count(*) from (select distinct * from typed)) - (select count(*) from dedup) n")
assert not con.sql("select 1 from typed where city like 'UNMAPPED%'").fetchall(), "unknown city spelling"