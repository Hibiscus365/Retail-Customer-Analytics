"""Read-only MySQL export for Retail Customer Analytics. Run from project root."""
import csv
from decimal import Decimal
from pathlib import Path
from getpass import getpass
from datetime import datetime
from tempfile import TemporaryDirectory
from collections import Counter
import sys

TABLES = {
    "DimProduct": ("dwd_product", "product_id manufacturer department brand commodity_desc sub_commodity_desc curr_size_of_product"),
    "DimWeek": ("ads_weekly_performance", "week_no first_day last_day observed_days is_comparable"),
    "FactBasket": ("dws_basket", "basket_id household_key store_id order_day week_no product_line_count distinct_products order_sales retail_discount coupon_discount coupon_match_discount has_fuel has_positive_quantity has_positive_sales has_coupon"),
    "FactTransaction": ("dwd_transaction", "household_key basket_id day product_id quantity sales_value store_id retail_disc week_no coupon_disc coupon_match_disc is_unmatched_product transaction_type"),
}
EXPECTED = dict(DimProduct=92353, DimWeek=102, FactBasket=276484,
                FactTransaction=2595732, households=2500, coupon_baskets=16751,
                zero_baskets=942, basket_sales=Decimal("8057463.08"),
                transaction_sales=Decimal("8057463.08"), comparable_weeks=99)

def connect():
    import pymysql
    params = dict(host="127.0.0.1", database="retail_analytics", charset="utf8mb4",
                  port=int(input("MySQL port [3306]: ").strip() or "3306"),
                  user=input("MySQL username [root]: ").strip() or "root",
                  password=getpass("MySQL password (hidden): "))
    return pymysql.connect(**params, cursorclass=pymysql.cursors.SSCursor)

def rows(db, name):
    source, columns = TABLES[name]
    query = "SELECT " + ", ".join(f"`{col}`" for col in columns.split()) + " FROM " + source
    with db.cursor() as cur:
        cur.execute(query)
        while batch := cur.fetchmany(10000):
            yield from batch

def require(condition, message):
    if not condition:
        raise ValueError(message)

def export(folder, households, read):
    stats = Counter()
    products, weeks, baskets, active = set(), {}, {}, set()
    for name, (_, columns) in TABLES.items():
        print("Reading", name, flush=True)
        with (folder / (name + ".csv")).open("w", newline="", encoding="utf-8-sig") as f:
            writer = csv.writer(f)
            writer.writerow(columns.split())
            for n, row in enumerate(read(name), 1):
                writer.writerow(row)
                stats[name] = n
                if name == "DimProduct":
                    key = row[0]
                    require(key is not None and key not in products, f"Invalid product key at row {n}")
                    products.add(key)
                elif name == "DimWeek":
                    w, start, end, days, comparable = row
                    require(w is not None and w not in weeks and comparable in (0,1), f"Invalid week row {n}")
                    weeks[w] = (start, end)
                    stats["comparable_weeks"] += comparable
                    stats["week_errors"] += int(comparable != int(w not in (1,2,102)) or days != end-start+1)
                elif name == "FactBasket":
                    b, h, store, day, w, lines, _, sales = row[:8]
                    require(b is not None and b not in baskets, f"Invalid basket key at row {n}")
                    require(sales is not None and row[-1] in (0,1), f"Invalid basket values at row {n}")
                    baskets[b] = [h, w, day, store, sales, lines]
                    active.add(h)
                    stats["basket_sales"] += sales
                    stats["zero_baskets"] += int(sales == 0)
                    stats["coupon_baskets"] += row[-1]
                    stats["invalid_households"] += int(h not in households)
                    stats["invalid_weeks"] += int(w not in weeks or day is None or not weeks[w][0] <= day <= weeks[w][1])
                else:
                    h, b, day, p, _, sales, store, _, w = row[:9]
                    require(sales is not None, f"Missing sales at row {n}")
                    stats["transaction_sales"] += sales
                    stats["unmatched_products"] += int(p not in products)
                    stats["source_unmatched_flags"] += int(row[11] != 0)
                    rec = baskets.get(b)
                    if rec is None or rec[:4] != [h, w, day, store]:
                        stats["basket_key_errors"] += 1
                    else:
                        rec[4] -= sales
                        rec[5] -= 1
                    if n % 250000 == 0:
                        print(f"  {n:,} lines", flush=True)
        print(f"{name}: {stats[name]:,}", flush=True)
    stats["households"] = len(active)
    stats["basket_reconciliation_errors"] = sum(r[4] != 0 or r[5] != 0 for r in baskets.values())
    checks = {**EXPECTED, **dict.fromkeys(["week_errors", "invalid_households", "invalid_weeks",
              "unmatched_products", "source_unmatched_flags", "basket_key_errors", "basket_reconciliation_errors"], 0)}
    failures = []
    with (folder / "validation.txt").open("w", encoding="utf-8") as log:
        for key, target in checks.items():
            ok = stats[key] == target
            message = f"{'PASS' if ok else 'REVIEW'} {key}: {stats[key]} (expected {target})"
            print(message)
            print(message, file=log)
            if not ok:
                failures.append(key)
    return failures

def main():
    processed = Path.cwd() / "data" / "processed"
    with (processed / "household_final_segmentation.csv").open(encoding="utf-8-sig", newline="") as f:
        keys = [int(r["household_key"]) for r in csv.DictReader(f)]
    require(len(keys) == len(set(keys)) == EXPECTED["households"], "Check household keys in segmentation CSV")
    with TemporaryDirectory(dir=processed, prefix="sales_tmp_") as tmp:
        folder = Path(tmp) / "sales"
        folder.mkdir()
        with connect() as db:
            with db.cursor() as cur:
                cur.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ")
                cur.execute("START TRANSACTION WITH CONSISTENT SNAPSHOT, READ ONLY")
            failures = export(folder, set(keys), lambda name: rows(db, name))
        status = "REVIEW" if failures else "PASS"
        dest = processed / "powerbi_sales"
        if failures or dest.exists():
            dest = processed / ("powerbi_sales_" + status + datetime.now().strftime("_%Y%m%d_%H%M%S_%f"))
        folder.rename(dest)
        print("Output:", dest)
        print("STATUS:", status)
        return int(bool(failures))

if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:
        print("STOP:", type(e).__name__, str(e))
        sys.exit(2)
