"""API integration tests using one rollback-only database connection."""

import main as m
from fastapi.testclient import TestClient
from contextlib import contextmanager


class Rollback(Exception):
    pass


def exercise(cur):
    @contextmanager
    def test_connection():
        yield cur

    m.connection = test_connection
    C, F, A = [TestClient(m.app) for _ in range(3)]

    def post(u, path, **data):
        res = u.post("/api/" + path, json=data)
        assert res.status_code == 200, (path, res.text)
        return res.json()

    def rows(u, p):
        r = u.get("/api/page/" + p)
        assert r.status_code == 200, (p, r.text)
        return r.json()["items"]

    tested = set()

    def do(u, path, i=0, **data):
        tested.add(path)
        print(path, flush=True)
        p, a = path.split("/")
        if not m.actions[path][-1]:
            row = rows(u, p)[i]
            assert a in row["actions"], (a, row)
            data["key"] = row["key"]
        return post(u, "action/" + path, **data)

    def first(u, p):
        return rows(u, p)[0]["data"]

    for u, role in [(C, "Client"), (F, "Freelancer")]:
        info = dict(
            email=role + "@downwork.invalid",
            password="OnlyForTests!",
            role=role,
            name="Integration " + role,
            city="Cairo",
            country="Egypt",
            industry="Design",
            headline="Testing",
            rate="22",
        )
        post(u, "auth/register", **info)
        post(u, "auth/logout")
        post(u, "auth/login", **info)
        assert u.get("/api/session").json()["user"]["role"] == role
    assert F.get("/api/page/Members").status_code == 403
    m.os.environ["DEMO_MODE"] = "1"
    post(A, "auth/demo", user_id=161)
    do(C, "Wallet/Deposit", amount=5000)
    do(C, "Payment methods/Add demo method", type="Test")
    do(
        C,
        "Wallet/Withdraw",
        amount=10,
        method_id=first(C, "Payment methods")["method_id"],
    )
    do(
        F,
        "Portfolio/Add portfolio",
        title="Test",
        description="Test",
        completed_on="2026-01-01",
    )
    do(F, "My Skills/Add skill", skill_id=1, proficiency_level="Expert")
    do(F, "My Skills/Edit proficiency", proficiency_level="Advanced")
    do(F, "My Skills/Remove")
    do(F, "My Languages/Add language", language_id=1)
    do(F, "My Languages/Remove")
    do(F, "My Specialties/Add category", category_id=1)
    do(F, "My Specialties/Remove")
    do(
        C,
        "Company/Edit company",
        industry="Tech",
        company_name="Test",
        description="Sample",
    )
    do(
        C,
        "Profile/Edit profile",
        display_name="Test",
        city="Giza",
        country="Egypt",
        bio="About",
    )
    do(
        F,
        "Expertise/Edit expertise",
        headline="Analyst",
        hourly_rate=30,
        experience_level="Senior",
        availability="Available",
    )
    for name, fields in [
        (
            "Education",
            dict(
                institution="Test",
                degree="BS",
                field_of_study="CS",
                start_date="2020-01-01",
            ),
        ),
        (
            "Experience",
            dict(
                company="Org",
                job_title="Test",
                description="Test",
                start_date="2020-01-01",
            ),
        ),
        ("Certificates", dict(name="Testing", issuer="Org", issue_date="2020-01-01")),
    ]:
        do(F, name + "/Add " + name.lower(), **fields)
        do(F, name + "/Edit", **fields)
        do(F, name + "/Delete")
    do(F, "Searches/Save search", query_text="Development")
    do(F, "Searches/Edit search", query_text="SQL")
    do(F, "Searches/Delete")
    do(C, "Lists/Create list", name="Test")
    do(C, "Lists/Rename", name="Team")
    do(C, "Talent/Add to list", list_id=first(C, "Lists")["list_id"])
    do(C, "Shortlist/Remove")
    do(C, "Lists/Delete")
    file = dict(
        file_name="Test",
        file_type="PDF",
        file_url="https://example.com",
        file_size_bytes=100,
    )
    for basis in ["Fixed", "Hourly"]:
        do(
            C,
            "My postings/Post a job",
            category_id=1,
            title="Integration " + basis,
            description="Test",
            budget=200,
            deadline="2030-01-01",
        )
        do(C, "My postings/Close job")
        do(C, "My postings/Reopen")
        do(C, "My postings/Add skill", skill_id=2)
        do(C, "My postings/Remove skill", skill_id=2)
        do(C, "My postings/Attach link", **file)
        do(C, "My postings/Remove link", attachment_no=1)
        do(C, "Talent/Invite", job_id=first(C, "My postings")["job_id"])
        do(F, "Invitations/Accept")
        do(F, "Jobs/Save job")
        do(F, "Saved jobs/Unsave")
        do(F, "Jobs/Apply", cover_letter="Hello", bid_amount=100, delivery_days=3)
        do(F, "Proposals/Attach link", **file)
        do(F, "Proposals/Remove link", attachment_no=1)
        do(F, "Proposals/Highlight work", item_no=1)
        do(F, "Proposals/Remove highlight", item_no=1)
        do(
            F,
            "Proposals/Edit proposal",
            cover_letter="Updated",
            bid_amount=110,
            delivery_days=2,
        )
        do(C, "Proposals/Negotiate")
        do(
            C,
            "Offers/Make offer",
            basis=basis,
            price_or_rate=100,
            weekly_cap=5,
            starts_on="2027-01-01",
            ends_on="2027-02-01",
            terms="Test",
        )
        do(F, "Offers/Accept offer")
        do(
            C,
            "Contracts/Request change",
            proposed_terms="Extend",
            new_end="2027-02-02",
            new_price=100,
        )
        do(F, "Changes/Approve")
        if basis == "Fixed":
            do(C, "Milestones/Fund milestone")
            do(F, "Milestones/Submit work", message_text="Done")
            do(
                F,
                "Deliveries/Attach link",
                kind="Sample",
                file_url="https://example.org",
            )
            do(F, "Deliveries/Remove link", attachment_no=1)
            do(C, "Deliveries/Request revision", feedback="Update")
            do(F, "Milestones/Submit work", message_text="Updated")
            do(C, "Deliveries/Approve & release", feedback="Good")
        else:
            do(C, "Contracts/Fund week", week_start="2027-01-01", hour_limit=5)
            do(F, "Weeks/Log hours", hours_worked=3, work_notes="Done")
            do(C, "Timesheets/Request revision", feedback="Review hours")
            do(F, "Weeks/Log hours", hours_worked=3, work_notes="Updated")
            do(C, "Timesheets/Approve & release", feedback="Yes")
        do(C, "Contracts/Complete contract")
        do(
            C,
            "Contracts/Review",
            rating=5,
            quality=5,
            deadlines=5,
            communication=5,
            professionalism=5,
            comment="Nice",
        )
        do(F, "Reviews/Reply", body="Thanks")
        do(C, "Reviews/Edit review", rating=4, comment="Good")
    assert first(F, "Wallet")["available_bal"] == 360
    assert first(C, "Wallet")["available_bal"] == 4570
    do(
        F,
        "My services/Create service",
        title="Testing",
        category="Testing",
        details="Test",
    )
    do(
        F,
        "My services/Add package",
        title="Test",
        price=100,
        scope_text="Testing",
        delivery_days=3,
        free_revisions=1,
    )
    do(F, "My services/Add FAQ", question="What?", answer="Service")
    do(F, "FAQs/Edit FAQ", question="What?", answer="Service")
    do(F, "FAQs/Delete")
    do(
        F,
        "Packages/Edit package",
        title="Test",
        price=100,
        scope_text="Testing",
        delivery_days=3,
        free_revisions=0,
        available=1,
    )
    do(C, "Services/Custom request", requirements="Custom")
    do(
        F,
        "Requests/Quote",
        title="Custom",
        price=100,
        scope_text="Testing",
        delivery_days=4,
        free_revisions=0,
    )
    for dispute in [False, True]:
        do(C, "Packages/Order package", requirements="Test")
        if dispute:
            do(C, "Orders/Dispute", reason="Missing")
            do(
                F,
                "Disputes/Add evidence",
                description="Here",
                file_url="https://example.org",
            )
            do(A, "Disputes/Resolve", client_refund_pct=50, notes="Split")
        else:
            do(F, "Orders/Submit work", message_text="Delivered")
            do(C, "Deliveries/Approve & release", feedback="Great")
    assert first(F, "Wallet")["available_bal"] == 495
    assert first(C, "Wallet")["available_bal"] == 4412.5
    do(C, "Talent/Message", subject="Interview", body="Hi")
    do(F, "Inbox/Reply", body="Hey")
    do(
        C,
        "Inbox/Schedule meeting",
        starts_at="2027-01-01T09:00",
        ends_at="2027-01-01T10:00",
    )
    do(C, "Talent/Report", reason="Test")
    do(A, "Reports/Moderate", action_taken="Test")
    do(F, "Notifications/Read all")
    do(C, "Inbox/Toggle archive")
    do(
        C,
        "Meetings/Reschedule",
        starts_at="2027-01-02T09:00",
        ends_at="2027-01-02T10:00",
    )
    do(C, "Meetings/Cancel meeting")
    do(C, "Talent/Block")
    do(C, "Blocked/Unblock")
    do(F, "Preferences/New preference", type="Task", channel="Web")
    do(F, "Preferences/Toggle")
    do(F, "Preferences/Delete")
    do(F, "Verification/Request verification")
    do(A, "Verification/Approved")
    do(A, "Reports/Tag keyword", keyword_id=1)
    do(A, "Members/Warn", reason="Example")
    do(A, "Announcements/Publish", title="Test", body="Test")
    do(A, "Announcements/Edit announcement", title="Test", body="Updated")
    do(A, "Templates/Create template", name="Test", body="Sample")
    do(
        A,
        "Fees/Set fee",
        fee_type="Commission",
        percentage=10,
        effective_from="2099-01-01",
    )

    def find(u, p, condition):
        return next(i for i, x in enumerate(rows(u, p)) if condition(x["data"]))

    do(A, "Templates/Edit", name="Sample", body="Body")
    do(A, "Keywords/Add keyword", word="test-keyword-xyz")
    assert first(A, "Keywords")["word"] == "test-keyword-xyz"
    do(A, "Keywords/Delete")
    do(A, "Settings/Edit", value=first(A, "Settings")["value"])
    do(
        A,
        "Administrators/Assign role",
        find(A, "Administrators", lambda r: r["admin_id"] == 164),
        admin_role_id=4,
    )
    do(A, "Members/Toggle suspension")
    assert F.get("/api/page/Wallet").status_code == 403
    do(A, "Members/Toggle suspension")
    do(F, "Verification/Request verification")
    do(A, "Verification/Declined")
    do(F, "Notifications/Mark read")
    do(C, "Payment methods/Add demo method", type="Remove")
    do(
        C,
        "Payment methods/Delete",
        find(C, "Payment methods", lambda r: r["type"] == "Remove"),
    )
    do(
        F,
        "Portfolio/Edit",
        title="New",
        description="Sample",
        completed_on="2026-01-01",
    )
    do(F, "Portfolio/Delete")
    do(
        F,
        "My services/Edit listing",
        title="Example",
        category="Testing",
        details="Sample",
        listing_status="Published",
    )
    do(C, "Packages/Order package", requirements="Cancel")
    do(A, "Escrow/Refund", reason="Test refund")
    do(
        C,
        "Orders/Review",
        rating=5,
        quality=5,
        communication=5,
        deadlines=5,
        professionalism=5,
        comment="Okay",
    )
    for action in ["Decline", "Withdraw", "Reject", "Dispute"]:
        job = dict(
            category_id=1,
            title="Test " + action,
            description="Testing",
            budget=100,
            deadline="2030-01-01",
        )
        do(C, "My postings/Post a job", **job)
        do(C, "My postings/Edit job", **job)
        do(C, "Talent/Invite", job_id=first(C, "My postings")["job_id"])
        if action == "Decline":
            do(F, "Invitations/Decline")
            do(A, "Listing moderation/Hide listing")
            do(A, "Listing moderation/Restore listing")
            continue
        do(F, "Jobs/Save job")
        do(F, "Jobs/Unsave")
        do(F, "Jobs/Save job")
        do(F, "Saved jobs/Apply", cover_letter="Test", bid_amount=100, delivery_days=3)
        if action == "Withdraw":
            do(F, "Proposals/Withdraw")
        if action == "Reject":
            do(C, "Proposals/Reject")
    do(C, "Proposals/Negotiate")
    for _ in range(2):
        do(
            C,
            "Offers/Make offer",
            basis="Fixed",
            price_or_rate=100,
            starts_on="2027-01-01",
            ends_on="2027-03-01",
            terms="Terms",
        )
        if not _:
            do(F, "Offers/Decline")
    do(F, "Offers/Accept offer")
    do(
        F,
        "Contracts/Request change",
        proposed_terms="Change",
        new_price=50,
        new_end="2027-01-15",
    )
    do(C, "Changes/Decline")
    do(
        C,
        "Contracts/Add milestone",
        title="Extra",
        details="Test",
        amount=100,
        due_on="2027-02-01",
    )
    do(C, "Milestones/Fund milestone")
    do(C, "Contracts/Dispute", reason="Missing")
    do(A, "Disputes/Resolve", client_refund_pct=100, notes="Return")
    do(F, "Jobs/Report", reason="Sample")
    do(C, "Services/Report", reason="Sample")
    do(F, "Reviews/Report", reason="Sample")
    thread = first(C, "Inbox")
    messages = C.get("/api/detail/Inbox/" + rows(C, "Inbox")[0]["key"]).json()["Thread"]
    do(
        C,
        "Inbox/Report message",
        message_id=messages[-1]["message_id"],
        reason="Sample",
    )
    do(C, "Inbox/Block member", member_id=messages[-1]["sender_id"])
    do(C, "Blocked/Unblock")
    for p in ["Jobs", "Services", "Proposals", "Contracts", "Orders", "Offers"]:
        do(F if p == "Jobs" else C, p + "/Message", subject="Test", body="Sample")
    for directory in ["Skill directory", "Language directory", "Category directory"]:
        do(A, directory + "/Create", name="000 Test")
        do(A, directory + "/Edit", name="000 Updated")
        do(A, directory + "/Delete")
    assert set(m.actions) == tested, set(m.actions) - tested
    print("PASS", len(tested), "distinct actions")


if __name__ == "__main__":
    try:
        with m.connection() as c:
            exercise(c)
            raise Rollback()
    except Rollback:
        print("Rolled back.")
