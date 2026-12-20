"""Render the runtime catalog as independent SSMS batches."""

from main import *


def sample(k):
    name = k.removeprefix("f_")
    if name in ("salt", "digest"):
        return "varbinary(64)=0x1234"
    if name in (
        "starts_on",
        "week_start",
        "start_date",
        "issue_date",
        "effective_from",
        "completed_on",
    ):
        return "date='20270101'"
    if name in ("ends_on", "deadline", "due_on", "new_end", "expiry_date", "end_date"):
        return "date='20270201'"
    if name in ("starts_at", "ends_at"):
        return "datetime2='20270101 " + ("12" if name == "starts_at" else "13") + ":00'"
    if name in numeric or name in ("base_amount", "current_rate_or_total"):
        return "decimal(18,2)=10.00"
    if (
        name in integer
        or name.endswith(("_id", "_no"))
        or name
        in "uid fid cid aid resolve manage reports billing person owner buyer provider available".split()
    ):
        value = dict(
            fid=41,
            provider=41,
            person=41,
            owner=41,
            freelancer_id=41,
            job_id=121,
            service_id=1,
            package_id=1,
            uid=1,
            cid=1,
            aid=161,
        ).get(name, 1)
        return "int=" + str(value)
    value = dict(
        role="Client",
        basis="Fixed",
        currency="USD",
        email="example-test@example.invalid",
        fee_type="Commission",
        listing_status="Published",
        file_url="https://example.org/",
    ).get(name, "Example")
    return "nvarchar(180)=N'" + value + "'"


def export():
    out = [
        "-- DownWork runtime SQL. Run selected batches in a fresh SSMS window with no open transactions.",
        "-- Change parameter defaults to match the selected record. Business rules may reject unmatched IDs.",
        "-- Writes roll back. SQL Server can still advance identity counters. Never run against production.",
        "USE [FreelanceMarketplace]; SET QUOTED_IDENTIFIER ON; SET ANSI_NULLS ON; SET NOCOUNT ON;\nGO",
    ]
    for i, (name, q) in enumerate(queries.items(), 1):
        out.append(
            f"\n-- {i:03d}. {pages.get(name.split('/')[0],('System',))[0]} | {name}"
        )
        args = list(dict.fromkeys(re.findall(pattern, q)))
        out.extend(f"DECLARE @arg_{k} {sample(k)};" for k in args)
        q = re.sub(pattern, r"@arg_\1", q)
        if re.search(r"\b(insert|delete|update)\b", q, re.I):
            q = (
                """IF @@TRANCOUNT<>0 THROW 50001,'Use a fresh session',1;
BEGIN TRY
 BEGIN TRANSACTION;
 """
                + q
                + """
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK TRANSACTION;
 PRINT ERROR_MESSAGE();
END CATCH;"""
            )
        out.extend([q, "GO"])
    (root / "database" / "03_Backend_Queries.sql").write_text(
        "\n".join(out) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    export()
