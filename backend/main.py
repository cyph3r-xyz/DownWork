import os, re, secrets, hashlib, hmac
from pathlib import Path
from contextlib import contextmanager
from datetime import date, datetime
from decimal import Decimal
import pyodbc
from dotenv import load_dotenv
from fastapi import FastAPI, Request, HTTPException
from fastapi.staticfiles import StaticFiles
from fastapi.responses import JSONResponse
from starlette.middleware.sessions import SessionMiddleware
from starlette.middleware.trustedhost import TrustedHostMiddleware

root = Path(__file__).resolve().parents[1]
load_dotenv(root / ".env")
env = os.getenv
app = FastAPI(title="DownWork")
app.add_middleware(
    SessionMiddleware,
    secret_key=env("SESSION_SECRET") or secrets.token_hex(32),
    same_site="strict",
    max_age=28800,
)
app.add_middleware(
    TrustedHostMiddleware, allowed_hosts=["localhost", "127.0.0.1", "testserver"]
)


@app.middleware("http")
async def local_only(request, call_next):
    if request.method == "POST" and request.headers.get("origin") not in (
        None,
        "http://localhost:5000",
        "http://127.0.0.1:5000",
    ):
        return JSONResponse({"detail": "Open DownWork on localhost:5000."}, 403)
    response = await call_next(request)
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["X-Content-Type-Options"] = "nosniff"
    if request.url.path.startswith("/api/"):
        response.headers["Cache-Control"] = "no-store"
    return response


queries = {}
pages = {}
actions = {}


def sql(name, query):
    queries[name] = query.strip()
    return name


def page(name, group, role, query):
    pages[name] = (group, role)
    sql(name, query + " OPTION(MAXDOP 1, MAX_GRANT_PERCENT=0.1)")


def act(page, label, fields, query, when=lambda r, u: True, global_=False):
    key = page + "/" + label
    actions[key] = (page, label, fields.split(), when, global_)
    sql(key, query)


def add(page, label, fields, query, when=lambda r, u: True):
    act(page, label, fields, query, when, True)


sql(
    "Account",
    """select u.user_id uid,display_name,email,city,country,bio,avatar_url,r.name role,f.freelancer_id fid,c.client_id cid,a.admin_id aid,
(select string_agg(p.perm_key,',') from Permission p join AdminRolePermission ar on ar.perm_id=p.perm_id where ar.role_id=a.role_id) permissions,
(select count(*) from Notification where user_id=u.user_id and read_at is null) unread,
w.available_bal balance,w.pending_bal pending
from [User] u join UserRole ur on ur.user_id=u.user_id join Role r on r.role_id=ur.role_id
left join FreelancerProfile f on f.user_id=u.user_id left join ClientProfile c on c.user_id=u.user_id
left join Admin a on a.user_id=u.user_id and a.status='Active' left join Wallet w on w.user_id=u.user_id
where u.user_id=:uid and u.status='Active' and (r.name!='Administrator' or a.admin_id is not null)""",
)
sql(
    "Login",
    "select u.user_id,salt,digest from [User] u join DownWorkCredential d on u.user_id=d.user_id where email=:email",
)
sql(
    "Demo",
    """select u.user_id,display_name,r.name role from [User] u join UserRole ur on u.user_id=ur.user_id join Role r on ur.role_id=r.role_id where u.user_id in (1,41,161) and email in ('mariam.mansour1@example.com','dina.khalil41@example.com','dina.adel161@example.com') and not exists(select 1 from DownWorkCredential d where d.user_id=u.user_id) and status='Active'""",
)
sql(
    "Register",
    """insert [User](display_name,email,status,city,country,created_at) values(:name,:email,'Active',:city,:country,sysdatetime());
declare @new int=scope_identity();
insert DownWorkCredential(user_id,salt,digest) values(@new,:salt,:digest);
insert UserRole(user_id,role_id) select @new,role_id from Role where name=:role;
if :role='Freelancer' insert FreelancerProfile(user_id,headline,hourly_rate,experience_level,availability) values(@new,:headline,:rate,'Entry','Available');
else insert ClientProfile(user_id,industry) values(@new,:industry);
insert Wallet(user_id,available_bal,pending_bal) values(@new,0,0);
select @new user_id;""",
)
sql(
    "Counts",
    """select (select count(*) from Job where job_status='Open') jobs,(select count(*) from Service where listing_status='Published') services,(select count(*) from FreelancerProfile) talent""",
)
sql("Categories", "select category_id id,name from Category order by name")
sql("Skills", "select skill_id id,name from Skill order by name")
sql("Languages", "select language_id id,name from Language")
sql(
    "My jobs",
    "select job_id id,title name from Job where client_id=:cid and job_status='Open'",
)
sql("My lists", "select list_id id,name from TalentList where client_id=:cid")
sql("Methods", "select method_id id,type name from PaymentMethod where user_id=:uid")


def notify(target, msg):
    return f";insert Notification(user_id,type,content,created_at) select {target},'DownWork',N'{msg}',sysdatetime() where not exists(select 1 from NotificationPreference where user_id={target} and type='DownWork' and channel='Web' and enabled=0);"


def client(r, u):
    return bool(u["cid"])


def seller(r, u):
    return bool(u["fid"])


def own(r, u):
    return r["owner"] == u["uid"] and bool(u["uid"])


def other(r, u):
    return bool(u["uid"]) and not own(r, u)


def permit(key):
    return lambda r, u: key in (u.get("permissions") or "").split(",")


jobs = """select j.*,c.user_id owner,u.display_name,u.country,k.name category,
(select string_agg(s.name,', ') from JobSkill js join Skill s on s.skill_id=js.skill_id where js.job_id=j.job_id) skills,
(select count(*) from Proposal where job_id=j.job_id) proposals,
(select count(*) from SavedJob where job_id=j.job_id and freelancer_id=:fid) saved,
(select count(*) from Proposal where job_id=j.job_id and freelancer_id=:fid) applied,
(select string_agg(file_url,' ') from JobAttachment where job_id=j.job_id) attachments
from Job j join ClientProfile c on j.client_id=c.client_id join [User] u on c.user_id=u.user_id join Category k on k.category_id=j.category_id where """
page(
    "Jobs",
    "Explore",
    "*",
    jobs
    + "j.job_status='Open' and u.status='Active' order by posted_at desc,j.job_id desc",
)
page(
    "Saved jobs",
    "Work",
    "F",
    jobs
    + "exists(select 1 from SavedJob where job_id=j.job_id and freelancer_id=:fid) order by j.job_id desc",
)
page("My postings", "Work", "C", jobs + "j.client_id=:cid order by job_id desc")
jobfields = "title category_id description budget deadline"
add(
    "My postings",
    "Post a job",
    jobfields,
    "insert Job(client_id,title,category_id,description,budget,deadline,job_status,posted_at) values(:cid,:f_title,:f_category_id,:f_description,:f_budget,:f_deadline,'Open',sysdatetime())",
)
act(
    "My postings",
    "Edit job",
    jobfields,
    "update Job set title=:f_title,category_id=:f_category_id,description=:f_description,budget=:f_budget,deadline=:f_deadline where job_id=:job_id",
)
act(
    "My postings",
    "Add skill",
    "skill_id",
    "insert JobSkill(job_id,skill_id) values(:job_id,:f_skill_id)",
)
act(
    "My postings",
    "Close job",
    "",
    "update Job set job_status='Closed' where job_id=:job_id",
    lambda r, u: r["job_status"] == "Open",
)
for p in ["Jobs", "Saved jobs"]:
    if p == "Jobs":
        act(
            p,
            "Save job",
            "",
            "insert SavedJob(job_id,freelancer_id) values(:job_id,:fid)",
            lambda r, u: seller(r, u) and not r["saved"],
        )
    act(
        p,
        "Unsave",
        "",
        "delete SavedJob where job_id=:job_id and freelancer_id=:fid",
        lambda r, u: seller(r, u) and r["saved"],
    )
    act(
        p,
        "Apply",
        "cover_letter bid_amount delivery_days",
        """insert Proposal(job_id,freelancer_id,proposal_status,cover_letter,bid_amount,delivery_days,submitted_at) values(:job_id,:fid,'Submitted',:f_cover_letter,:f_bid_amount,:f_delivery_days,sysdatetime())"""
        + notify(":owner", "New proposal received."),
        lambda r, u: seller(r, u) and not r["applied"] and r["job_status"] == "Open",
    )
page("Searches", "Work", "F", "select * from SavedSearch where freelancer_id=:fid")
add(
    "Searches",
    "Save search",
    "query_text",
    "insert SavedSearch(freelancer_id,query_text) values(:fid,:f_query_text)",
)
act("Searches", "Delete", "", "delete SavedSearch where search_id=:search_id")
page(
    "Talent",
    "Explore",
    "*",
    """select f.*,u.user_id owner,u.display_name,u.bio,u.city,u.country,u.avatar_url,
(select avg(cast(rating as decimal(5,2))) from Review where subject_id=u.user_id) rating,
(select string_agg(name,', ') from Skill s join FreelancerSkill fs on fs.skill_id=s.skill_id where fs.freelancer_id=f.freelancer_id) skills,
(select string_agg(name,', ') from Category s join FreelancerCategory fs on fs.category_id=s.category_id where fs.freelancer_id=f.freelancer_id) category
from FreelancerProfile f join [User] u on f.user_id=u.user_id where u.status='Active' order by f.freelancer_id desc""",
)
act(
    "Talent",
    "Invite",
    "job_id",
    """if not exists(select 1 from Job where job_id=:f_job_id and client_id=:cid and job_status='Open') throw 50000,'Choose an open job',1;
insert JobInvitation(job_id,freelancer_id,status,invited_at) values(:f_job_id,:freelancer_id,'Pending',sysdatetime())"""
    + notify(":owner", "You have a new job invitation."),
    client,
)
page("Lists", "Work", "C", "select * from TalentList where client_id=:cid")
add(
    "Lists",
    "Create list",
    "name",
    "insert TalentList(client_id,name) values(:cid,:f_name)",
)
act(
    "Talent",
    "Add to list",
    "list_id",
    """if not exists(select 1 from TalentList where list_id=:f_list_id and client_id=:cid) throw 50000,'Choose your list',1;
insert TalentListMember(list_id,freelancer_id) values(:f_list_id,:freelancer_id)""",
    client,
)
page(
    "Shortlist",
    "Work",
    "C",
    "select m.*,l.name,u.display_name from TalentListMember m join TalentList l on l.list_id=m.list_id join FreelancerProfile f on f.freelancer_id=m.freelancer_id join [User] u on u.user_id=f.user_id where l.client_id=:cid",
)
act(
    "Shortlist",
    "Remove",
    "",
    "delete TalentListMember where list_id=:list_id and freelancer_id=:freelancer_id",
)
page(
    "Invitations",
    "Work",
    "CF",
    """select i.*,j.title,j.description,j.budget,u.display_name from JobInvitation i join Job j on i.job_id=j.job_id join FreelancerProfile f on f.freelancer_id=i.freelancer_id join [User] u on u.user_id=f.user_id where j.client_id=:cid or i.freelancer_id=:fid order by invitation_id desc""",
)
for choice in ["Accepted", "Declined"]:
    act(
        "Invitations",
        choice[:-2] if choice == "Accepted" else "Decline",
        "",
        f"update JobInvitation set status='{choice}' where invitation_id=:invitation_id",
        lambda r, u: seller(r, u) and r["status"] in ["Pending", "Sent"],
    )
page(
    "Proposals",
    "Work",
    "CF",
    """select p.*,j.title,j.job_status,c.user_id buyer,f.user_id provider,u.display_name,
case when c.user_id=:uid then f.user_id else c.user_id end owner
from Proposal p join Job j on p.job_id=j.job_id join ClientProfile c on j.client_id=c.client_id join FreelancerProfile f on f.freelancer_id=p.freelancer_id join [User] u on u.user_id=f.user_id where j.client_id=:cid or p.freelancer_id=:fid order by proposal_id desc""",
)


def live(r, u):
    return r["job_status"] == "Open" and r["proposal_status"] not in [
        "Accepted",
        "Rejected",
        "Declined",
        "Withdrawn",
    ]


act(
    "Proposals",
    "Withdraw",
    "",
    "update Proposal set proposal_status='Withdrawn' where proposal_id=:proposal_id",
    lambda r, u: seller(r, u) and live(r, u),
)
act(
    "Proposals",
    "Reject",
    "",
    "update Proposal set proposal_status='Rejected' where proposal_id=:proposal_id",
    lambda r, u: client(r, u) and live(r, u),
)
act(
    "Proposals",
    "Negotiate",
    "",
    """if not exists(select 1 from Negotiation where proposal_id=:proposal_id)
insert Negotiation(client_id,freelancer_id,job_id,proposal_id,opened_at) values(:buyer,:provider,:job_id,:proposal_id,sysdatetime());update Proposal set proposal_status='Negotiating' where proposal_id=:proposal_id"""
    + notify(":owner", "Negotiation opened. Check your offers."),
    lambda r, u: client(r, u) and live(r, u) and r["proposal_status"] != "Negotiating",
)


page(
    "Profile",
    "Account",
    "CFA",
    "select display_name,email,city,country,bio,avatar_url from [User] where user_id=:uid",
)
act(
    "Profile",
    "Edit profile",
    "display_name city country bio? avatar_url?",
    "update [User] set display_name=:f_display_name,city=:f_city,country=:f_country,bio=:f_bio,avatar_url=:f_avatar_url where user_id=:uid",
)
page(
    "Expertise",
    "Account",
    "F",
    "select * from FreelancerProfile where freelancer_id=:fid",
)
act(
    "Expertise",
    "Edit expertise",
    "headline hourly_rate experience_level availability",
    "update FreelancerProfile set headline=:f_headline,hourly_rate=:f_hourly_rate,experience_level=:f_experience_level,availability=:f_availability where freelancer_id=:fid",
)
page(
    "Company",
    "Account",
    "C",
    "select c.industry,p.company_name,p.description from ClientProfile c left join CompanyProfile p on c.client_id=p.client_id where c.client_id=:cid",
)
act(
    "Company",
    "Edit company",
    "industry company_name description",
    """update ClientProfile set industry=:f_industry where client_id=:cid;
update CompanyProfile set company_name=:f_company_name,description=:f_description where client_id=:cid;
if @@rowcount=0 insert CompanyProfile(client_id,company_name,description) values(:cid,:f_company_name,:f_description)""",
)
for p, t, k, fields in [
    (
        "Portfolio",
        "PortfolioItem",
        "item_no",
        "title description project_url? image_url? completed_on",
    ),
    (
        "Education",
        "Education",
        "education_no",
        "institution degree field_of_study start_date end_date?",
    ),
    (
        "Experience",
        "Experience",
        "experience_no",
        "company job_title description start_date end_date?",
    ),
    (
        "Certificates",
        "Certification",
        "certification_no",
        "name issuer issue_date expiry_date? credential_url?",
    ),
]:
    cols = fields.replace("?", "").split()
    page(p, "Account", "F", f"select * from {t} where freelancer_id=:fid")
    sql("Public " + p, f"select * from {t} where freelancer_id=:person")
    add(
        p,
        "Add " + p.lower(),
        fields,
        f"insert {t}(freelancer_id,{k},{','.join(cols)}) select :fid,isnull(max({k}),0)+1,{','.join(':f_'+c for c in cols)} from {t} where freelancer_id=:fid",
    )
    act(
        p,
        "Edit",
        fields,
        f"update {t} set "
        + ",".join(c + "=:f_" + c for c in cols)
        + f" where freelancer_id=:fid and {k}=:{k}",
    )
    act(p, "Delete", "", f"delete {t} where freelancer_id=:fid and {k}=:{k}")
for p, t, key, field in [
    ("Skills", "Skill", "skill_id", "fid"),
    ("Languages", "Language", "language_id", "uid"),
    ("Specialties", "Category", "category_id", "fid"),
]:
    table = ("User" if field == "uid" else "Freelancer") + t
    fk = "user_id" if field == "uid" else "freelancer_id"
    page(
        "My " + p,
        "Account",
        "CF" if field == "uid" else "F",
        f"select x.*,y.name from {table} x join {t} y on x.{key}=y.{key} where {fk}=:{field}",
    )
    extra = p == "Skills"
    add(
        "My " + p,
        "Add " + t.lower(),
        key + (" proficiency_level" if extra else ""),
        f"insert {table}({fk},{key}"
        + (",proficiency_level" if extra else "")
        + f") values(:{field},:f_{key}"
        + (", :f_proficiency_level" if extra else "")
        + ")",
    )
    act("My " + p, "Remove", "", f"delete {table} where {fk}=:{field} and {key}=:{key}")
services = """select s.*,s.seller_id owner,u.display_name,u.country,
(select min(price) from Package where service_id=s.service_id and availability=1 and request_id is null) price,
(select avg(cast(rating as decimal(5,2))) from Review where subject_id=s.seller_id) rating
from Service s join [User] u on u.user_id=s.seller_id where """
page(
    "Services",
    "Explore",
    "*",
    services
    + "listing_status='Published' and u.status='Active' order by service_id desc",
)
page("My services", "Work", "F", services + "seller_id=:uid order by service_id desc")
add(
    "My services",
    "Create service",
    "title category details",
    "insert Service(seller_id,title,category,details,listing_status,created_at) values(:uid,:f_title,:f_category,:f_details,'Published',sysdatetime())",
)
act(
    "My services",
    "Edit listing",
    "title category details listing_status",
    "update Service set title=:f_title,category=:f_category,details=:f_details,listing_status=:f_listing_status where service_id=:service_id",
    lambda r, u: r["listing_status"] != "Hidden",
)
package = "title scope_text price delivery_days free_revisions"
act(
    "My services",
    "Add package",
    package,
    "insert Package(service_id,title,scope_text,price,currency,delivery_days,free_revisions,availability) values(:service_id,:f_title,:f_scope_text,:f_price,'USD',:f_delivery_days,:f_free_revisions,1)",
)
act(
    "My services",
    "Add FAQ",
    "question answer",
    "insert FAQ(service_id,question,answer) values(:service_id,:f_question,:f_answer)",
)
page(
    "FAQs",
    "Explore",
    "*",
    "select q.*,s.seller_id owner from FAQ q join Service s on q.service_id=s.service_id where s.seller_id=:uid or listing_status='Published' order by faq_id desc",
)
act("FAQs", "Delete", "", "delete FAQ where faq_id=:faq_id", own)
page(
    "Packages",
    "Explore",
    "*",
    """select p.*,s.seller_id owner,s.title service_name,s.listing_status from Package p join Service s on s.service_id=p.service_id left join CustomRequest r on r.request_id=p.request_id where s.seller_id=:uid or (s.listing_status='Published' and p.availability=1 and (p.request_id is null or r.client_id=:uid)) order by package_id desc""",
)
act(
    "Packages",
    "Edit package",
    package + " available",
    "update Package set title=:f_title,scope_text=:f_scope_text,price=:f_price,delivery_days=:f_delivery_days,free_revisions=:f_free_revisions,availability=:f_available where package_id=:package_id",
    own,
)
act(
    "Services",
    "Custom request",
    "requirements",
    "insert CustomRequest(service_id,client_id,requirements,requested_at,request_status) values(:service_id,:uid,:f_requirements,sysdatetime(),'Pending')"
    + notify(":owner", "New custom request."),
    client,
)
page(
    "Requests",
    "Work",
    "CF",
    "select r.*,s.title,s.seller_id from CustomRequest r join Service s on s.service_id=r.service_id where r.client_id=:uid or s.seller_id=:uid order by request_id desc",
)
act(
    "Requests",
    "Quote",
    package,
    "insert Package(service_id,request_id,title,scope_text,price,currency,delivery_days,free_revisions,availability) values(:service_id,:request_id,:f_title,:f_scope_text,:f_price,'USD',:f_delivery_days,:f_free_revisions,1);update CustomRequest set request_status='Quoted' where request_id=:request_id"
    + notify(":client_id", "Custom package ready in Packages."),
    seller,
)


def fund(kind, key, amount, buyer, provider, stage="null"):
    links = ",".join(
        key if kind == x else "null" for x in ["Milestone", "Week", "Order"]
    )
    return f"""
declare @base decimal(18,2)={amount}, @payer int={buyer}, @payee int={provider},
@fee decimal(8,3)=(select top 1 percentage from FeeRate where fee_type='Client fee' and effective_from<=getdate() order by effective_from desc,rate_id desc),
@comm decimal(8,3)=(select top 1 percentage from FeeRate where fee_type='Commission' and effective_from<=getdate() order by effective_from desc,rate_id desc);
declare @cost decimal(18,2)=round(@base*@fee/100,2);
update Wallet set available_bal=available_bal-@base-@cost where user_id=@payer and available_bal>=@base+@cost;
if @@rowcount=0 throw 50000,'Insufficient balance including client fee. Deposit in Wallet.',1;
insert Escrow(payer_id,payee_id,source_type,source_id,stage_no,base_amount,client_fee_rate,commission_rate,client_fee,commission,status,contract_id,week_id,order_id)
values(@payer,@payee,'{kind}',{key},{stage},@base,@fee,@comm,@cost,round(@base*@comm/100,2),'Held',{links});
declare @esc int=scope_identity();
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select wallet_id,'Escrow','Debit',@base+@cost,sysdatetime(),@esc from Wallet where user_id=@payer;
insert Invoice(escrow_id,doc_type,number) values(@esc,'Invoice',concat('DW-',newid()));
"""


act(
    "Packages",
    "Order package",
    "requirements",
    """insert ServiceOrder(package_id,buyer_id,price,currency,scope_text,delivery_days,free_revisions,requirements,ordered_at,started_at,order_status)
values(:package_id,:uid,:price,:currency,:scope_text,:delivery_days,:free_revisions,:f_requirements,sysdatetime(),sysdatetime(),'In progress');
declare @ord int=scope_identity();"""
    + fund("Order", "@ord", ":price", ":uid", ":owner")
    + notify(":owner", "New funded order."),
    client,
)
page(
    "Orders",
    "Work",
    "CF",
    """select o.*,s.title,s.seller_id provider,o.buyer_id buyer,case when buyer_id=:uid then seller_id else buyer_id end owner from ServiceOrder o join Package p on o.package_id=p.package_id join Service s on s.service_id=p.service_id where buyer_id=:uid or seller_id=:uid order by order_id desc""",
)

page(
    "Offers",
    "Work",
    "CF",
    """select n.negotiation_id,n.job_id,n.proposal_id,n.client_id buyer,n.freelancer_id provider,j.title,j.job_status,p.proposal_status,case when n.client_id=:uid then n.freelancer_id else n.client_id end owner,
o.version_no,o.sender_id,o.basis,o.price_or_rate,o.weekly_cap,o.starts_on,o.ends_on,o.offer_status,
(select string_agg(terms,' | ') from Clause where negotiation_id=n.negotiation_id and version_no=o.version_no) terms
from Negotiation n left join Job j on n.job_id=j.job_id left join Proposal p on n.proposal_id=p.proposal_id outer apply(select top 1 * from Offer where negotiation_id=n.negotiation_id order by version_no desc)o where :uid in(n.client_id,n.freelancer_id) order by n.negotiation_id desc""",
)


def openoffer(r, u):
    return live(r, u) and r["offer_status"] != "Accepted"


act(
    "Offers",
    "Make offer",
    "basis price_or_rate weekly_cap? starts_on ends_on terms",
    """declare @v int=isnull(:version_no,0)+1;
if :f_basis='Hourly' and :f_weekly_cap is null throw 50000,'Specify weekly hours',1;
update Offer set offer_status='Superseded' where negotiation_id=:negotiation_id and offer_status='Pending';
insert Offer(negotiation_id,version_no,sender_id,basis,price_or_rate,currency,weekly_cap,starts_on,ends_on,offer_status,sent_at)
values(:negotiation_id,@v,:uid,:f_basis,:f_price_or_rate,'USD',:f_weekly_cap,:f_starts_on,:f_ends_on,'Pending',sysdatetime());
insert Clause(negotiation_id,version_no,kind,terms) values(:negotiation_id,@v,'Scope',:f_terms);
if :f_basis='Fixed' insert OfferStage(stage_no,negotiation_id,version_no,title,details,amount,due_on) values(1,:negotiation_id,@v,:title,:f_terms,:f_price_or_rate,:f_ends_on);"""
    + notify(":owner", "New offer ready to review."),
    openoffer,
)


def received(r, u):
    return (
        openoffer(r, u)
        and r["offer_status"] == "Pending"
        and r["sender_id"] != u["uid"]
    )


act(
    "Offers",
    "Decline",
    "",
    "update Offer set offer_status='Declined' where negotiation_id=:negotiation_id and version_no=:version_no",
    received,
)
act(
    "Offers",
    "Accept offer",
    "",
    """update Offer set offer_status='Accepted' where negotiation_id=:negotiation_id and version_no=:version_no;
update Job set job_status='In progress' where job_id=:job_id;
update Proposal set proposal_status='Accepted' where proposal_id=:proposal_id;
insert Contract(negotiation_id,version_no,job_id,proposal_id,accepted_by,accepted_at,contract_status,current_end,current_rate_or_total)
values(:negotiation_id,:version_no,:job_id,:proposal_id,:uid,sysdatetime(),'Active',:ends_on,:price_or_rate);
declare @ct int=scope_identity();
insert ContractEvent(contract_id,actor_id,event_type,details,occurred_at) values(@ct,:uid,'Accepted','Contract started',sysdatetime());
insert Milestone(contract_id,stage_no,title,details,amount,due_on,stage_status) select @ct,stage_no,title,details,amount,due_on,'Pending' from OfferStage where negotiation_id=:negotiation_id and version_no=:version_no;"""
    + notify(":owner", "Offer accepted. Check Contracts for next steps."),
    received,
)
contractjoin = " from Contract c join Negotiation n on n.negotiation_id=c.negotiation_id join Offer o on o.negotiation_id=c.negotiation_id and o.version_no=c.version_no left join Job j on j.job_id=c.job_id "
party = "n.client_id buyer,n.freelancer_id provider,case when n.client_id=:uid then n.freelancer_id else n.client_id end owner"
scope = " where :uid in(n.client_id,n.freelancer_id) "
page(
    "Contracts",
    "Work",
    "CF",
    "select c.*,j.title,o.basis,o.weekly_cap,"
    + party
    + contractjoin
    + scope
    + "order by c.contract_id desc",
)


def active(r, u):
    return r["contract_status"] == "Active"


act(
    "Contracts",
    "Fund week",
    "week_start hour_limit",
    """if :f_hour_limit>:weekly_cap throw 50000,'Weekly cap exceeded',1;
insert WorkWeek(contract_id,week_start,rate,hour_limit) values(:contract_id,:f_week_start,:current_rate_or_total,:f_hour_limit);
declare @wk int=scope_identity();"""
    + fund(
        "Week", "@wk", ":current_rate_or_total * :f_hour_limit", ":buyer", ":provider"
    ),
    lambda r, u: client(r, u) and active(r, u) and r["basis"] == "Hourly",
)
act(
    "Contracts",
    "Add milestone",
    "title details amount due_on",
    """insert Milestone(contract_id,stage_no,title,details,amount,due_on,stage_status) select :contract_id,isnull(max(stage_no),0)+1,:f_title,:f_details,:f_amount,:f_due_on,'Pending' from Milestone where contract_id=:contract_id""",
    lambda r, u: client(r, u) and active(r, u) and r["basis"] == "Fixed",
)
act(
    "Contracts",
    "Request change",
    "proposed_terms new_end new_price",
    """insert ChangeRequest(contract_id,requested_by,kind,proposed_terms,new_end,new_price,decision,requested_at) values(:contract_id,:uid,'Terms',:f_proposed_terms,:f_new_end,:f_new_price,'Pending',sysdatetime())"""
    + notify(":owner", "Contract change requested."),
    active,
)
page(
    "Changes",
    "Work",
    "CF",
    "select x.*,j.title,c.contract_status"
    + contractjoin
    + " join ChangeRequest x on c.contract_id=x.contract_id "
    + scope
    + "order by change_id desc",
)
for d in ["Approve", "Decline"]:
    act(
        "Changes",
        d,
        "",
        f"update ChangeRequest set decided_by=:uid,decision='{d}d',decided_at=sysdatetime() where change_id=:change_id;"
        + (
            "update Contract set current_end=:new_end,current_rate_or_total=:new_price where contract_id=:contract_id;"
            if d == "Approve"
            else ""
        ),
        lambda r, u: active(r, u)
        and r["requested_by"] != u["uid"]
        and r["decision"] == "Pending",
    )
page(
    "Milestones",
    "Work",
    "CF",
    "select m.*,c.contract_status,"
    + party
    + contractjoin
    + " join Milestone m on m.contract_id=c.contract_id "
    + scope
    + "order by m.contract_id desc",
)
act(
    "Milestones",
    "Fund milestone",
    "",
    fund("Milestone", ":contract_id", ":amount", ":buyer", ":provider", ":stage_no")
    + "update Milestone set stage_status='Funded' where contract_id=:contract_id and stage_no=:stage_no;"
    + notify(":owner", "Milestone funded."),
    lambda r, u: client(r, u) and active(r, u) and r["stage_status"] == "Pending",
)
page(
    "Weeks",
    "Work",
    "CF",
    "select w.*,j.title,c.contract_status,e.status,"
    + party
    + contractjoin
    + " join WorkWeek w on w.contract_id=c.contract_id join Escrow e on e.week_id=w.week_id "
    + scope
    + "order by week_id desc",
)
act(
    "Weeks",
    "Log hours",
    "hours_worked work_notes",
    """if :f_hours_worked>:hour_limit or exists(select 1 from Timesheet where week_id=:week_id and decision in ('Pending','Approved')) throw 50000,'Check hours and existing timesheets',1;
insert Timesheet(week_id,hours_worked,work_notes,submitted_at,decision) values(:week_id,:f_hours_worked,:f_work_notes,sysdatetime(),'Pending')"""
    + notify(":owner", "Timesheet submitted."),
    lambda r, u: seller(r, u) and active(r, u) and r["status"] == "Held",
)
page(
    "Timesheets",
    "Work",
    "CF",
    "select t.*,w.contract_id,w.rate,e.escrow_id,e.status,"
    + party
    + contractjoin
    + " join WorkWeek w on w.contract_id=c.contract_id join Timesheet t on t.week_id=w.week_id join Escrow e on e.week_id=w.week_id "
    + scope
    + "order by timesheet_id desc",
)


for p, key in [("Orders", "order_id"), ("Milestones", "contract_id")]:
    stage = ":stage_no" if p == "Milestones" else "null"
    act(
        p,
        "Submit work",
        "message_text",
        f"""if exists(select 1 from Submission where {key}=:{key} and isnull(stage_no,0)=isnull({stage},0) and decision='Pending') throw 50000,'Submission awaiting review',1;
 insert Submission({key},stage_no,author_id,message_text,submitted_at,decision) values(:{key},{stage},:uid,:f_message_text,sysdatetime(),'Pending')"""
        + notify(":owner", "Delivery submitted for review."),
        lambda r, u: seller(r, u)
        and (
            r.get("order_status") == "In progress" or r.get("stage_status") == "Funded"
        ),
    )
page(
    "Deliveries",
    "Work",
    "CF",
    """select s.*,e.escrow_id,e.status,e.payer_id buyer,e.payee_id provider,case when e.payer_id=:uid then e.payee_id else e.payer_id end owner
from Submission s join Escrow e on e.order_id=s.order_id or (e.contract_id=s.contract_id and e.stage_no=s.stage_no) where :uid in(e.payer_id,e.payee_id) order by submission_id desc""",
)


def settle(refund, condition, reason):
    return f"""
declare @payment table(id int,buyer int,seller int,back decimal(18,2),fee decimal(18,2),net decimal(18,2),ord int,ct int,stage int);
insert @payment select e.escrow_id,e.payer_id,e.payee_id,round(e.base_amount*x.frac,2),round(e.client_fee*x.frac,2),
(e.base_amount-e.commission)-round((e.base_amount-e.commission)*x.frac,2),e.order_id,e.contract_id,e.stage_no
from Escrow e left join WorkWeek w on e.week_id=w.week_id cross apply(select {refund} frac)x where e.status='Held' and ({condition});
if not exists(select 1 from @payment) throw 50000,'No eligible held funds',1;
update e set status=case when p.back=e.base_amount then 'Refunded' else 'Released' end,released_by=:uid from Escrow e join @payment p on e.escrow_id=p.id;
insert Refund(escrow_id,amount,client_fee_returned,reason) select id,back,fee,{reason} from @payment where back>0;
declare @credits table(id int,person int,amount decimal(18,2),kind varchar(20));
insert @credits select id,buyer,back+fee,'Refund' from @payment where back+fee>0 union all select id,seller,net,'Release' from @payment where net>0;
update w set available_bal=available_bal+v.total from Wallet w join (select person,sum(amount) total from @credits group by person)v on v.person=w.user_id;
insert WalletTransaction(wallet_id,type,direction,amount,created_at,escrow_id) select w.wallet_id,x.kind,'Credit',x.amount,sysdatetime(),x.id from @credits x join Wallet w on w.user_id=x.person;
update ServiceOrder set order_status='Completed' where order_id in(select ord from @payment);
update m set stage_status='Approved' from Milestone m join @payment p on m.contract_id=p.ct and m.stage_no=p.stage;
"""


uncontested = """not exists(select 1 from Dispute d where (d.order_id=e.order_id or d.contract_id=coalesce(e.contract_id,w.contract_id)) and d.status='Open')"""
for p, t, k in [
    ("Deliveries", "Submission", "submission_id"),
    ("Timesheets", "Timesheet", "timesheet_id"),
]:
    for label, status in [
        ("Approve & release", "Approved"),
        ("Request revision", "Revision"),
    ]:
        release = (
            settle(
                (
                    "1.0-cast(:hours_worked as decimal(18,6))/w.hour_limit"
                    if p == "Timesheets"
                    else "0.0"
                ),
                "e.escrow_id=:escrow_id and " + uncontested,
                "'Unused hours'",
            )
            if status == "Approved"
            else ""
        )
        reviewer = ",reviewer_id=:uid" if p == "Deliveries" else ""
        act(
            p,
            label,
            "feedback",
            release
            + f"update {t} set decision='{status}',feedback=:f_feedback,reviewed_at=sysdatetime(){reviewer} where {k}=:{k};"
            + notify(":owner", "Your work was reviewed."),
            lambda r, u: client(r, u)
            and r["decision"] == "Pending"
            and r["status"] == "Held",
        )
act(
    "Contracts",
    "Complete contract",
    "",
    """if exists(select 1 from Escrow e left join WorkWeek w on e.week_id=w.week_id where coalesce(e.contract_id,w.contract_id)=:contract_id and e.status='Held') or exists(select 1 from Milestone where contract_id=:contract_id and stage_status!='Approved') throw 50000,'Finish outstanding work first',1;
update Contract set contract_status='Completed' where contract_id=:contract_id;
update Job set job_status='Completed' where job_id=:job_id;"""
    + notify(":owner", "Contract completed."),
    lambda r, u: client(r, u) and active(r, u),
)
for p, key in [("Orders", "order_id"), ("Contracts", "contract_id")]:
    act(
        p,
        "Review",
        "rating comment quality communication deadlines professionalism",
        f"""insert Review(author_id,subject_id,{key},rating,comment,quality,communication,deadlines,professionalism,created_at)
 values(:uid,:owner,:{key},:f_rating,:f_comment,:f_quality,:f_communication,:f_deadlines,:f_professionalism,sysdatetime())"""
        + notify(":owner", "New review received."),
        lambda r, u: "Completed" in (r.get("order_status"), r.get("contract_status")),
    )
    act(
        p,
        "Dispute",
        "reason",
        f"""if exists(select 1 from Dispute where {key}=:{key} and status='Open') throw 50000,'Already disputed',1;
 if not exists(select 1 from Escrow e left join WorkWeek w on w.week_id=e.week_id where {"e.order_id" if p=='Orders' else "coalesce(e.contract_id,w.contract_id)"}=:{key} and e.status='Held') throw 50000,'Disputes require held funds',1;
 insert Dispute(opened_by,{key},status,reason,opened_at) values(:uid,:{key},'Open',:f_reason,sysdatetime())"""
        + notify(":owner", "Dispute opened."),
        lambda r, u: "Completed"
        not in (r.get("order_status"), r.get("contract_status")),
    )
page(
    "Reviews",
    "Explore",
    "*",
    "select r.*,u.display_name,v.display_name recipient,b.body reply from Review r join [User] u on r.author_id=u.user_id join [User] v on r.subject_id=v.user_id left join ReviewReply b on b.review_id=r.review_id order by review_id desc",
)
act(
    "Reviews",
    "Reply",
    "body",
    "insert ReviewReply(review_id,created_at,body) values(:review_id,sysdatetime(),:f_body)",
    lambda r, u: r["subject_id"] == u["uid"] and not r["reply"],
)
act(
    "Reviews",
    "Edit review",
    "rating comment",
    "update Review set rating=:f_rating,comment=:f_comment,edited_at=sysdatetime() where review_id=:review_id",
    lambda r, u: r["author_id"] == u["uid"],
)
page(
    "Disputes",
    "Support",
    "CFA",
    """select d.*,r.notes,r.client_refund_pct from Dispute d left join Ruling r on d.dispute_id=r.dispute_id where :resolve=1 or d.opened_by=:uid or exists(select 1 from Escrow e left join WorkWeek w on e.week_id=w.week_id where :uid in(e.payer_id,e.payee_id) and (d.order_id=e.order_id or d.contract_id=coalesce(e.contract_id,w.contract_id))) order by d.dispute_id desc""",
)
act(
    "Disputes",
    "Add evidence",
    "description file_url",
    """insert Evidence(dispute_id,evidence_no,submitted_by,description,file_url,submitted_at) select :dispute_id,isnull(max(evidence_no),0)+1,:uid,:f_description,:f_file_url,sysdatetime() from Evidence where dispute_id=:dispute_id""",
    lambda r, u: r["status"] == "Open" and not u["aid"],
)
sql("Evidence", "select * from Evidence where dispute_id=:dispute_id")
act(
    "Disputes",
    "Resolve",
    "client_refund_pct notes",
    settle(
        "cast(:f_client_refund_pct as decimal(9,4))/100.0",
        "e.order_id=:order_id or coalesce(e.contract_id,w.contract_id)=:contract_id",
        ":f_notes",
    )
    + """insert Ruling(ruling_no,dispute_id,admin_id,ruled_at,notes,client_refund_pct) values(1,:dispute_id,:aid,sysdatetime(),:f_notes,:f_client_refund_pct);
update Dispute set status='Resolved',resolved_at=sysdatetime(),admin_id=:aid where dispute_id=:dispute_id""",
    lambda r, u: r["status"] == "Open"
    and permit("billing.refund")(r, u)
    and permit("reports.resolve")(r, u),
)
page(
    "Wallet",
    "Money",
    "CF",
    "select wallet_id,available_bal,pending_bal from Wallet where user_id=:uid",
)
act(
    "Wallet",
    "Deposit",
    "amount",
    """declare @ref varchar(36)=convert(varchar(36),newid());
insert GatewayRequest(wallet_id,idempotency_key,purpose,gateway_ref,status) values(:wallet_id,@ref,'Deposit',@ref,'Succeeded');
declare @req int=scope_identity();
insert GatewayEvent(request_id,gateway_event_id,verified,result) values(@req,@ref,1,'Succeeded');
update Wallet set available_bal=available_bal+:f_amount where wallet_id=:wallet_id;
insert WalletTransaction(wallet_id,type,direction,amount,created_at,request_id) values(:wallet_id,'Deposit','Credit',:f_amount,sysdatetime(),@req)""",
)
act(
    "Wallet",
    "Withdraw",
    "amount method_id",
    """if not exists(select 1 from PaymentMethod where method_id=:f_method_id and user_id=:uid) throw 50000,'Add a payment method',1;
update Wallet set available_bal=available_bal-:f_amount where wallet_id=:wallet_id and available_bal>=:f_amount;
if @@rowcount=0 throw 50000,'Insufficient balance',1;
insert Withdrawal(wallet_id,method_id,amount,status) values(:wallet_id,:f_method_id,:f_amount,'Completed');
declare @wd int=scope_identity();
insert WalletTransaction(wallet_id,type,direction,amount,created_at,withdrawal_id) values(:wallet_id,'Withdrawal','Debit',:f_amount,sysdatetime(),@wd)""",
)
page(
    "Payment methods",
    "Money",
    "CF",
    "select method_id,type from PaymentMethod where user_id=:uid",
)
add(
    "Payment methods",
    "Add demo method",
    "type",
    "insert PaymentMethod(user_id,type,token) values(:uid,:f_type,concat('demo-',newid()))",
)
act("Payment methods", "Delete", "", "delete PaymentMethod where method_id=:method_id")
page(
    "Transactions",
    "Money",
    "CFA",
    "select t.* from WalletTransaction t join Wallet w on t.wallet_id=w.wallet_id where w.user_id=:uid or :billing=1 order by txn_id desc",
)
page(
    "Escrow",
    "Money",
    "CFA",
    """select e.*,i.number invoice,r.amount refund,r.client_fee_returned,r.reason from Escrow e left join Invoice i on e.escrow_id=i.escrow_id left join Refund r on e.escrow_id=r.escrow_id where :uid in(payer_id,payee_id) or :billing=1 order by e.escrow_id desc""",
)
act(
    "Escrow",
    "Refund",
    "reason",
    settle("1.0", "e.escrow_id=:escrow_id and " + uncontested, ":f_reason"),
    lambda r, u: r["status"] == "Held" and permit("billing.refund")(r, u),
)

block = """if exists(select 1 from UserBlock where (blocker_id=:uid and blocked_id=:owner) or (blocker_id=:owner and blocked_id=:uid)) throw 50000,'Contact blocked',1;"""
for p in ["Talent", "Jobs", "Services", "Proposals", "Contracts", "Orders", "Offers"]:
    act(
        p,
        "Message",
        "subject body",
        block
        + """insert Conversation(title,is_group,created_at) values(:f_subject,0,sysdatetime());
 declare @chat int=scope_identity();
 insert ConversationParticipant(conversation_id,user_id,joined_at) values(@chat,:uid,sysdatetime()),(@chat,:owner,sysdatetime());
 insert Message(conversation_id,sender_id,body,sent_at) values(@chat,:uid,:f_body,sysdatetime());"""
        + notify(":owner", "New message in Inbox."),
        other,
    )
participants = " join ConversationParticipant cp on cp.conversation_id=c.conversation_id where cp.user_id=:uid "
page(
    "Inbox",
    "Connect",
    "CFA",
    """select c.*,cp.archived_at,(select string_agg(display_name,', ') from ConversationParticipant p join [User] u on u.user_id=p.user_id where p.conversation_id=c.conversation_id and p.user_id<>:uid) people,
(select max(sent_at) from Message where conversation_id=c.conversation_id) latest from Conversation c"""
    + participants
    + "order by latest desc",
)
sql(
    "Thread",
    """select m.*,u.display_name,(select string_agg(file_url,' ') from MessageAttachment where message_id=m.message_id) attachments from Message m join [User] u on u.user_id=m.sender_id where conversation_id=:conversation_id order by message_id""",
)
act(
    "Inbox",
    "Reply",
    "body file_url?",
    """if exists(select 1 from ConversationParticipant p join UserBlock b on (b.blocker_id=p.user_id and b.blocked_id=:uid) or (b.blocked_id=p.user_id and b.blocker_id=:uid) where p.conversation_id=:conversation_id) throw 50000,'Contact blocked',1;
insert Message(conversation_id,sender_id,body,sent_at) values(:conversation_id,:uid,:f_body,sysdatetime());
declare @msg int=scope_identity();
if :f_file_url is not null insert MessageAttachment(attachment_no,message_id,file_name,file_url) values(1,@msg,'Link',:f_file_url);
insert Notification(user_id,type,content,created_at) select user_id,'Message','New reply in Inbox',sysdatetime() from ConversationParticipant cp where conversation_id=:conversation_id and user_id<>:uid and not exists(select 1 from NotificationPreference np where np.user_id=cp.user_id and np.type='Message' and np.channel='Web' and np.enabled=0)""",
)
act(
    "Inbox",
    "Schedule meeting",
    "starts_at ends_at",
    "insert Meeting(conversation_id,scheduled_by,starts_at,ends_at) values(:conversation_id,:uid,:f_starts_at,:f_ends_at)",
)
act(
    "Inbox",
    "Toggle archive",
    "",
    "update ConversationParticipant set archived_at=case when archived_at is null then sysdatetime() end where conversation_id=:conversation_id and user_id=:uid",
)
page(
    "Meetings",
    "Connect",
    "CFA",
    "select m.*,c.title from Meeting m join Conversation c on m.conversation_id=c.conversation_id"
    + participants
    + "order by starts_at desc",
)
act(
    "Meetings",
    "Cancel meeting",
    "",
    "delete Meeting where meeting_id=:meeting_id",
    lambda r, u: r["scheduled_by"] == u["uid"],
)
page(
    "Notifications",
    "Connect",
    "CFA",
    "select * from Notification where user_id=:uid order by notification_id desc",
)
act(
    "Notifications",
    "Mark read",
    "",
    "update Notification set read_at=sysdatetime() where notification_id=:notification_id",
    lambda r, u: not r["read_at"],
)
add(
    "Notifications",
    "Read all",
    "",
    "update Notification set read_at=sysdatetime() where user_id=:uid and read_at is null",
)
page(
    "Preferences",
    "Account",
    "CFA",
    "select * from NotificationPreference where user_id=:uid",
)
add(
    "Preferences",
    "New preference",
    "type channel",
    "insert NotificationPreference(user_id,type,channel,enabled) values(:uid,:f_type,:f_channel,1)",
)
act(
    "Preferences",
    "Toggle",
    "",
    "update NotificationPreference set enabled=1-enabled where user_id=:uid and type=:type and channel=:channel",
)
act(
    "Talent",
    "Block",
    "",
    "insert UserBlock(blocker_id,blocked_id,created_at) values(:uid,:owner,sysdatetime())",
    other,
)
page(
    "Blocked",
    "Account",
    "CFA",
    "select blocked_id,display_name from UserBlock join [User] on blocked_id=user_id where blocker_id=:uid",
)
act(
    "Blocked",
    "Unblock",
    "",
    "delete UserBlock where blocker_id=:uid and blocked_id=:blocked_id",
)


for p, k in [
    ("Jobs", "job_id"),
    ("Services", "service_id"),
    ("Reviews", "review_id"),
    ("Talent", "user_id"),
]:
    act(
        p,
        "Report",
        "reason",
        f"insert Report(filed_by,{k},reason,status,created_at) values(:uid,:{k},:f_reason,'Open',sysdatetime())",
        lambda r, u: bool(u["uid"]),
    )
page(
    "Reports",
    "Support",
    "CFA",
    "select * from Report where filed_by=:uid or :reports=1 order by report_id desc",
)
act(
    "Reports",
    "Moderate",
    "action_taken",
    """insert ModerationCase(admin_id,status) values(:aid,'Resolved');
declare @case int=scope_identity();
update Report set case_id=@case,admin_id=:aid,status='Resolved',handled_at=sysdatetime(),action_taken=:f_action_taken where report_id=:report_id""",
    permit("reports.resolve"),
)
page(
    "Members",
    "Manage",
    "users.review",
    "select u.user_id,u.display_name,u.email,u.city,u.country,u.status,u.created_at,a.admin_id from [User] u left join Admin a on u.user_id=a.user_id order by u.user_id desc",
)
act(
    "Members",
    "Toggle suspension",
    "",
    """update [User] set status=case when status='Active' then 'Suspended' else 'Active' end where user_id=:user_id and not exists(select 1 from Admin where user_id=:user_id)""",
    lambda r, u: r["user_id"] != u["uid"] and not r["admin_id"],
)
act(
    "Members",
    "Warn",
    "reason",
    "insert Warning(admin_id,user_id,reason,issued_at) values(:aid,:user_id,:f_reason,sysdatetime())"
    + notify(":user_id", "A warning was issued. See Warnings."),
)
page(
    "Warnings",
    "Support",
    "CFA",
    "select * from Warning where user_id=:uid or :manage=1 order by warning_id desc",
)
page(
    "Verification",
    "Account",
    "CFA",
    "select * from VerificationRequest where user_id=:uid or :manage=1 order by request_id desc",
)
add(
    "Verification",
    "Request verification",
    "",
    "insert VerificationRequest(user_id,status,requested_at) values(:uid,'Pending',sysdatetime())",
    lambda r, u: not u["aid"],
)
for d in ["Approved", "Declined"]:
    act(
        "Verification",
        d,
        "",
        f"update VerificationRequest set status='{d}',reviewed_by=:aid,reviewed_at=sysdatetime() where request_id=:request_id"
        + notify(":user_id", "Verification decision available."),
        lambda r, u: permit("users.review")(r, u) and r["status"] == "Pending",
    )
page(
    "Announcements",
    "Connect",
    "CFA",
    "select * from Announcement order by announcement_id desc",
)
add(
    "Announcements",
    "Publish",
    "title body",
    """insert Announcement(admin_id,title,body,published_at) values(:aid,:f_title,:f_body,sysdatetime());
declare @news int=scope_identity();
insert Notification(user_id,type,content,created_at,announcement_id) select user_id,'Announcement',:f_title,sysdatetime(),@news from [User] u where status='Active' and not exists(select 1 from NotificationPreference np where np.user_id=u.user_id and np.type='Announcement' and np.channel='Web' and np.enabled=0)""",
    permit("content.edit"),
)
page("Settings", "Manage", "settings.write", "select * from PlatformConfig")
act(
    "Settings",
    "Edit",
    "value",
    "update PlatformConfig set value=:f_value,admin_id=:aid where config_key=:config_key",
)
page("Fees", "Manage", "settings.write", "select * from FeeRate order by rate_id desc")
add(
    "Fees",
    "Set fee",
    "fee_type percentage effective_from",
    "insert FeeRate(set_by,fee_type,percentage,effective_from) values(:uid,:f_fee_type,:f_percentage,:f_effective_from)",
)
page(
    "Keywords",
    "Manage",
    "content.edit",
    "select * from ProhibitedKeyword order by keyword_id desc",
)
add(
    "Keywords",
    "Add keyword",
    "word",
    "insert ProhibitedKeyword(admin_id,word) values(:aid,:f_word)",
)
act("Keywords", "Delete", "", "delete ProhibitedKeyword where keyword_id=:keyword_id")
page(
    "Templates",
    "Manage",
    "content.edit",
    "select * from NotificationTemplate order by template_id desc",
)
add(
    "Templates",
    "Create template",
    "name body",
    "insert NotificationTemplate(admin_id,name,body) values(:aid,:f_name,:f_body)",
)
act(
    "Templates",
    "Edit",
    "name body",
    "update NotificationTemplate set name=:f_name,body=:f_body,admin_id=:aid where template_id=:template_id",
)
page("Audit", "Manage", "audit.read", "select * from AuditLog order by log_id desc")
sql(
    "Audit action",
    "insert AuditLog(admin_id,action_type,logged_at) values(:aid,:action,sysdatetime())",
)
page(
    "Statistics",
    "Manage",
    "A",
    """select (select count(*) from [User]) members,(select count(*) from Contract) contracts,(select count(*) from ServiceOrder) orders,(select count(*) from Report where status='Open') open_reports,(select sum(base_amount) from Escrow where status='Held') held_usd""",
)
page(
    "Dashboard",
    "Home",
    "CFA",
    """select (select count(*) from Job where client_id=:cid) postings,(select count(*) from Proposal p join Job j on p.job_id=j.job_id where j.client_id=:cid or p.freelancer_id=:fid) proposals,
(select count(*) from Contract c join Negotiation n on n.negotiation_id=c.negotiation_id where :uid in(n.client_id,n.freelancer_id) and contract_status='Active') active_contracts,
(select count(*) from ServiceOrder o join Package p on o.package_id=p.package_id join Service s on p.service_id=s.service_id where :uid in(o.buyer_id,s.seller_id) and order_status='In progress') active_orders,
(select count(*) from SavedJob where freelancer_id=:fid) saved_jobs""",
)
# Scoped child resources. Their parent must already be visible to the caller.
sql(
    "Record contract activity",
    "insert ContractEvent(contract_id,actor_id,event_type,details,occurred_at) values(:contract_id,:uid,'Update',:action,sysdatetime())",
)
detail_queries = {}


def detail(parent, label, query):
    key = parent + " details / " + label
    sql(key, query)
    detail_queries.setdefault(parent, {})[label] = key


for p, t, k, rule in [
    ("My postings", "JobAttachment", "job_id", client),
    ("Proposals", "ProposalAttachment", "proposal_id", seller),
    ("Deliveries", "SubmissionAttachment", "submission_id", seller),
]:
    if p == "Deliveries":
        fields = "kind file_url"
        cols = "kind,location"
        vals = ":f_kind,:f_file_url"
    else:
        fields = "file_name file_url file_type file_size_bytes"
        cols = "file_name,file_url,file_type,file_size_bytes,uploaded_at"
        vals = ":f_file_name,:f_file_url,:f_file_type,:f_file_size_bytes,sysdatetime()"
    act(
        p,
        "Attach link",
        fields,
        f"insert {t}({k},attachment_no,{cols}) select :{k},isnull(max(attachment_no),0)+1,{vals} from {t} where {k}=:{k}",
        rule,
    )
    detail(p, "Files", f"select * from {t} where {k}=:{k}")
    act(
        p,
        "Remove link",
        "attachment_no",
        f"delete {t} where {k}=:{k} and attachment_no=:f_attachment_no",
        rule,
    )
for p in ["Jobs", "Saved jobs"]:
    detail(p, "Files", "select * from JobAttachment where job_id=:job_id")
    detail(
        p,
        "About the client",
        "select u.display_name,c.industry,p.company_name,p.description from ClientProfile c join [User] u on u.user_id=c.user_id left join CompanyProfile p on p.client_id=c.client_id where c.client_id=:client_id",
    )
detail(
    "Proposals",
    "Highlights",
    "select p.* from ProposalHighlight h join PortfolioItem p on h.freelancer_id=p.freelancer_id and h.item_no=p.item_no where h.proposal_id=:proposal_id",
)
act(
    "Proposals",
    "Highlight work",
    "item_no",
    "insert ProposalHighlight(proposal_id,freelancer_id,item_no) values(:proposal_id,:fid,:f_item_no)",
    seller,
)
act(
    "Proposals",
    "Remove highlight",
    "item_no",
    "delete ProposalHighlight where proposal_id=:proposal_id and freelancer_id=:fid and item_no=:f_item_no",
    seller,
)
act(
    "Proposals",
    "Edit proposal",
    "cover_letter bid_amount delivery_days",
    "update Proposal set cover_letter=:f_cover_letter,bid_amount=:f_bid_amount,delivery_days=:f_delivery_days where proposal_id=:proposal_id",
    lambda r, u: seller(r, u) and live(r, u),
)
act(
    "My postings",
    "Remove skill",
    "skill_id",
    "delete JobSkill where job_id=:job_id and skill_id=:f_skill_id",
)
act(
    "My postings",
    "Reopen",
    "",
    "update Job set job_status='Open' where job_id=:job_id",
    lambda r, u: r["job_status"] == "Closed",
)
act(
    "My Skills",
    "Edit proficiency",
    "proficiency_level",
    "update FreelancerSkill set proficiency_level=:f_proficiency_level where freelancer_id=:fid and skill_id=:skill_id",
)
act(
    "Lists",
    "Rename",
    "name",
    "update TalentList set name=:f_name where list_id=:list_id",
)
act(
    "Lists",
    "Delete",
    "",
    "delete TalentListMember where list_id=:list_id;delete TalentList where list_id=:list_id",
)
act(
    "FAQs",
    "Edit FAQ",
    "question answer",
    "update FAQ set question=:f_question,answer=:f_answer where faq_id=:faq_id",
    own,
)
act(
    "Searches",
    "Edit search",
    "query_text",
    "update SavedSearch set query_text=:f_query_text where search_id=:search_id",
)
act(
    "Meetings",
    "Reschedule",
    "starts_at ends_at",
    "update Meeting set starts_at=:f_starts_at,ends_at=:f_ends_at where meeting_id=:meeting_id",
    lambda r, u: r["scheduled_by"] == u["uid"],
)
act(
    "Inbox",
    "Report message",
    "message_id reason",
    """if not exists(select 1 from Message where message_id=:f_message_id and conversation_id=:conversation_id and sender_id<>:uid) throw 50000,'Select a received message from this thread',1;
insert Report(filed_by,message_id,reason,status,created_at) values(:uid,:f_message_id,:f_reason,'Open',sysdatetime())""",
)
act(
    "Inbox",
    "Block member",
    "member_id",
    """if not exists(select 1 from ConversationParticipant where user_id=:f_member_id and conversation_id=:conversation_id) throw 50000,'Choose a member of this thread',1;
insert UserBlock(blocker_id,blocked_id,created_at) values(:uid,:f_member_id,sysdatetime())""",
)
detail(
    "Inbox",
    "Members",
    "select p.user_id,u.display_name from ConversationParticipant p join [User] u on u.user_id=p.user_id where p.conversation_id=:conversation_id",
)
detail(
    "Contracts",
    "Activity",
    "select * from ContractEvent where contract_id=:contract_id order by event_id desc",
)
detail(
    "Offers",
    "Versions",
    "select * from Offer where negotiation_id=:negotiation_id order by version_no desc",
)
detail(
    "Offers",
    "Stages",
    "select * from OfferStage where negotiation_id=:negotiation_id and version_no=:version_no",
)
detail(
    "Wallet",
    "Withdrawals",
    "select * from Withdrawal where wallet_id=:wallet_id order by withdrawal_id desc",
)
detail(
    "Wallet",
    "Gateway history",
    "select g.purpose,g.gateway_ref,g.status,e.verified,e.result from GatewayRequest g left join GatewayEvent e on g.request_id=e.request_id where wallet_id=:wallet_id",
)
detail(
    "Reports",
    "Case",
    "select m.*,p.word from ModerationCase m left join CaseKeyword ck on m.case_id=ck.case_id left join ProhibitedKeyword p on ck.keyword_id=p.keyword_id where m.case_id=:case_id",
)
act(
    "Reports",
    "Tag keyword",
    "keyword_id",
    "insert CaseKeyword(case_id,keyword_id) values(:case_id,:f_keyword_id)",
    lambda r, u: permit("reports.resolve")(r, u) and r["case_id"],
)
page(
    "Administrators",
    "Manage",
    "settings.write",
    """select a.admin_id,a.user_id,u.display_name,a.status,r.role_name,a.owner_id,o.email owner_email,
(select string_agg(p.perm_key,', ') from Permission p join AdminRolePermission ap on ap.perm_id=p.perm_id where ap.role_id=r.role_id) privileges
from Admin a join [User] u on u.user_id=a.user_id join AdminRole r on a.role_id=r.role_id left join Owner o on o.owner_id=a.owner_id""",
)
act(
    "Administrators",
    "Assign role",
    "admin_role_id",
    "update Admin set role_id=:f_admin_role_id where admin_id=:admin_id",
    lambda r, u: r["admin_id"] != u["aid"],
)
sql("Admin roles", "select role_id id,role_name name from AdminRole")
sql(
    "Portfolio choices",
    "select item_no id,title name from PortfolioItem where freelancer_id=:fid",
)
sql("Keyword choices", "select keyword_id id,word name from ProhibitedKeyword")
page(
    "Listing moderation",
    "Manage",
    "content.edit",
    """select 'Job' kind,job_id record_id,title,job_status status from Job union all select 'Service',service_id,title,listing_status from Service order by record_id desc""",
)
act(
    "Listing moderation",
    "Hide listing",
    "",
    """if :kind='Job' update Job set job_status='Hidden' where job_id=:record_id;
else update Service set listing_status='Hidden' where service_id=:record_id""",
    lambda r, u: r["status"] in ["Published", "Open"],
)
act(
    "Listing moderation",
    "Restore listing",
    "",
    """if :kind='Job' update Job set job_status='Open' where job_id=:record_id;
else update Service set listing_status='Published' where service_id=:record_id""",
    lambda r, u: r["status"] == "Hidden",
)
for label, table, k in [
    ("Skill directory", "Skill", "skill_id"),
    ("Language directory", "Language", "language_id"),
    ("Category directory", "Category", "category_id"),
]:
    page(label, "Manage", "settings.write", f"select * from {table} order by name")
    add(label, "Create", "name", f"insert {table}(name) values(:f_name)")
    act(label, "Edit", "name", f"update {table} set name=:f_name where {k}=:{k}")
    act(label, "Delete", "", f"delete {table} where {k}=:{k}")
act(
    "Announcements",
    "Edit announcement",
    "title body",
    "update Announcement set title=:f_title,body=:f_body where announcement_id=:announcement_id",
    permit("content.edit"),
)
act(
    "Preferences",
    "Delete",
    "",
    "delete NotificationPreference where user_id=:uid and type=:type and channel=:channel",
)
sql(
    "Public Languages",
    "select l.name from UserLanguage ul join Language l on ul.language_id=l.language_id join FreelancerProfile f on ul.user_id=f.user_id where f.freelancer_id=:person",
)
sql(
    "Public Skills",
    "select s.name,fs.proficiency_level from FreelancerSkill fs join Skill s on s.skill_id=fs.skill_id where fs.freelancer_id=:person",
)

choices = {
    "basis": ["Fixed", "Hourly"],
    "available": ["1", "0"],
    "listing_status": ["Published", "Paused"],
    "fee_type": ["Client fee", "Commission"],
    "experience_level": ["Entry", "Intermediate", "Senior"],
    "availability": ["Available", "Part-time", "Unavailable"],
}
lookups = {
    "admin_role_id": "Admin roles",
    "keyword_id": "Keyword choices",
    "item_no": "Portfolio choices",
    "category_id": "Categories",
    "skill_id": "Skills",
    "language_id": "Languages",
    "job_id": "My jobs",
    "method_id": "Methods",
    "list_id": "My lists",
}
numeric = set(
    "amount budget bid_amount price hourly_rate price_or_rate new_price hours_worked percentage client_refund_pct rate".split()
)
integer = set(
    "delivery_days weekly_cap hour_limit free_revisions quality communication deadlines professionalism rating file_size_bytes attachment_no message_id member_id".split()
) | set(lookups)


def check(ok, msg="Access denied", code=403):
    if not ok:
        raise HTTPException(code, msg)


def validate(fields, data):
    result = {}
    for key in fields:
        name = key.rstrip("?")
        x = str(data[name] if data.get(name) is not None else "").strip()
        check(x or key.endswith("?"), name + " is required", 422)
        if x:
            check(len(x) <= 8000, "Text too long", 422)
            if name in ("starts_at", "ends_at"):
                try:
                    x = datetime.fromisoformat(x)
                except ValueError:
                    raise HTTPException(422, "Enter a valid meeting time")
            if re.search(
                r"(_date|_on|deadline|week_start|effective_from|new_end)$", name
            ):
                try:
                    x = date.fromisoformat(x)
                except ValueError:
                    raise HTTPException(422, "Enter a valid date")
            if name in choices:
                check(x in choices[name], "Invalid choice", 422)
            if name.endswith("_url"):
                check(
                    re.match(r"https?://[^\s]+$", x),
                    "Use a full http or https URL",
                    422,
                )
            if name in numeric | integer:
                check(
                    re.fullmatch(
                        r"\d{1,9}(\.\d{1,2})?" if name in numeric else r"\d{1,9}", x
                    ),
                    "Check " + name,
                    422,
                )
                x = Decimal(x) if name in numeric else int(x)
                check(
                    x > 0
                    or name in ["free_revisions", "percentage", "client_refund_pct"],
                    "Enter a positive value",
                    422,
                )
        if name in ("client_refund_pct", "percentage"):
            check(x <= 100, "Use a percentage from 0 to 100", 422)
        result["f_" + name] = x or (0 if x == 0 else None)
    return result


@contextmanager
def connection():
    db = pyodbc.connect(
        "DRIVER={"
        + env("DB_DRIVER", "ODBC Driver 18 for SQL Server")
        + "};SERVER="
        + env("DB_SERVER", "localhost")
        + ";DATABASE="
        + env("DB_NAME", "FreelanceMarketplace")
        + ";Trusted_Connection=yes;Encrypt=yes;TrustServerCertificate="
        + env("DB_TRUST_CERT", "yes"),
        timeout=6,
    )
    try:
        cur = db.cursor()
        cur.execute(queries["Transaction"])
        yield cur
        db.commit()
    except:
        db.rollback()
        raise
    finally:
        db.close()


sql(
    "Transaction",
    "SET NOCOUNT ON; SET XACT_ABORT ON; SET TRANSACTION ISOLATION LEVEL SERIALIZABLE;",
)
pattern = r":(\w+)"


def run(cur, key, params={}):
    q = queries[key]
    cur.execute(re.sub(pattern, "?", q), [params[x] for x in re.findall(pattern, q)])
    while True:
        if cur.description:
            names = [x[0] for x in cur.description]
            return [dict(zip(names, row)) for row in cur.fetchall()]
        if not cur.nextset():
            return []


@app.exception_handler(pyodbc.Error)
async def sql_error(req, err):
    import logging

    logging.error("Database operation failed, SQLSTATE %s", err.args[0])
    msg = str(err)
    detail = "Database operation failed. Check server logs and connection."
    if "50000" in msg:
        detail = msg.split("[SQL Server]")[-1].split(" (50000)")[0]
    elif "UNIQUE" in msg or "duplicate" in msg:
        detail = "This entry already exists."
    elif "constraint" in msg:
        detail = "Check values and linked records."
    elif "truncated" in msg:
        detail = "Please shorten the text."
    return JSONResponse({"detail": detail}, 409)


def account(c, req):
    uid = req.session.get("id")
    rows = run(c, "Account", dict(uid=uid)) if uid else []
    u = rows[0] if rows else dict(uid=0, role="", cid=None, fid=None, aid=None)
    for k, v in [
        ("manage", "users.review"),
        ("billing", "billing.read"),
        ("reports", "reports.read"),
        ("resolve", "reports.resolve"),
    ]:
        u[k] = int(permit(v)(None, u))
    return u


def allowed(u):
    return {
        p: g
        for p, (g, r) in pages.items()
        if r == "*"
        or (u["uid"] and (permit(r)(None, u) if "." in r else u["role"][0] in r))
    }


def demo(c):
    return run(c, "Demo") if env("DEMO_MODE") == "1" else []


def digest(p, s):
    return hashlib.pbkdf2_hmac("sha256", p.encode(), s, 600000)


@app.post("/api/auth/{mode}")
def auth(mode: str, data: dict, request: Request):
    if mode == "logout":
        request.session.clear()
        return {}
    with connection() as c:
        email = str(data.get("email", "")).strip().lower()
        password = str(data.get("password", ""))
        if mode == "demo":
            uid = data.get("user_id")
            check(uid in [d["user_id"] for d in demo(c)])
        elif mode == "register":
            role = data.get("role")
            check(
                role in ["Client", "Freelancer"]
                and len(password) >= 8
                and re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email),
                "Enter a valid email and at least eight password characters.",
                422,
            )
            values = validate(
                ["name", "city", "country"]
                + (["headline", "rate"] if role == "Freelancer" else ["industry"]),
                data,
            )
            salt = secrets.token_bytes(32)
            args = dict(
                email=email,
                salt=salt,
                digest=digest(password, salt),
                role=role,
                headline="",
                rate=0,
                industry="",
            )
            args.update({k[2:]: v for k, v in values.items()})
            uid = run(c, "Register", args)[0]["user_id"]
        else:
            rows = run(c, "Login", dict(email=email))
            check(
                mode == "login"
                and rows
                and hmac.compare_digest(
                    rows[0]["digest"], digest(password, rows[0]["salt"])
                ),
                "Email or password incorrect",
                401,
            )
            uid = rows[0]["user_id"]
        check(run(c, "Account", dict(uid=uid)), "Account inactive")
    request.session.clear()
    request.session["id"] = uid
    return {"ok": True}


@app.get("/api/session")
def session(request: Request):
    with connection() as c:
        u = account(c, request)
        return dict(
            user=u,
            pages=allowed(u),
            demo=demo(c),
            counts=run(c, "Counts")[0],
            choices=choices,
            options={
                k: run(c, q, u)
                for k, q in lookups.items()
                if (k != "admin_role_id" or permit("settings.write")(None, u))
                and (k != "keyword_id" or u["resolve"])
            },
            numeric=list(numeric),
            integer=list(integer),
        )


def commands(p, row, u):
    return {
        label: fields
        for page, label, fields, test, glob in actions.values()
        if p == page and glob == (row is None) and test(row, u)
    }


def token(r):
    return hashlib.sha256(repr(r).encode()).hexdigest()[:24]


@app.get("/api/page/{page}")
def listing(page: str, request: Request):
    with connection() as c:
        u = account(c, request)
        check(page in allowed(u))
        return dict(
            actions=commands(page, None, u),
            items=[
                dict(data=r, key=token(r), actions=commands(page, r, u))
                for r in run(c, page, u)
            ],
        )


def locate(c, p, u, k):
    check(p in allowed(u))
    r = next((r for r in run(c, p, u) if token(r) == k), None)
    check(r is not None, "Record changed. Refresh and try again.", 409)
    return r


@app.get("/api/detail/{page}/{key}")
def details(page: str, key: str, request: Request):
    with connection() as c:
        u = account(c, request)
        row = locate(c, page, u, key)
        if page == "Talent":
            return {
                q[7:]: run(c, q, dict(person=row["freelancer_id"]))
                for q in queries
                if q.startswith("Public ")
            }
        extra = {
            label: run(c, q, row) for label, q in detail_queries.get(page, {}).items()
        }
        if page in ["Inbox", "Disputes"]:
            q = "Thread" if page == "Inbox" else "Evidence"
            extra[q] = run(c, q, row)
        return extra


@app.post("/api/action/{page}/{label}")
def action(page: str, label: str, request: Request, data: dict):
    with connection() as c:
        u = account(c, request)
        key = page + "/" + label
        check(u["uid"] and page in allowed(u) and key in actions)
        row = None if actions[key][-1] else locate(c, page, u, data.get("key"))
        cmds = commands(page, row, u)
        check(label in cmds)
        values = validate(cmds[label], data)
        args = {**(row or {}), **u, **values, "action": key}
        run(c, key, args)
        if (
            row
            and row.get("contract_id")
            and page
            in ("Contracts", "Changes", "Milestones", "Timesheets", "Deliveries")
        ):
            run(c, "Record contract activity", args)
        if u["aid"]:
            run(c, "Audit action", args)
    return {"ok": True}


app.mount(
    "/", StaticFiles(directory=root / "frontend" / "dist", html=True, check_dir=False)
)
if __name__ == "__main__":
    import uvicorn

    uvicorn.run(app, host="127.0.0.1", port=5000)
