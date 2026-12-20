import React, { useState as state, useEffect as effect } from "react";
import { createRoot } from "react-dom/client";
import {
  Search,
  Bookmark,
  Bell,
  ArrowUpRight,
  ArrowRight,
  MapPin,
  SlidersHorizontal,
  X,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Clock3,
  BriefcaseBusiness,
  Star,
  MessageSquare,
  Menu,
  Check,
  LoaderCircle,
  Layers,
  FileText,
  Globe,
  Wallet,
  LayoutDashboard,
  LogOut,
  UserRound,
  BadgeCheck,
  Users,
  CalendarDays,
  Inbox,
  Shield,
  Settings,
  Plus,
  RefreshCw,
} from "lucide-react";
import "./style.css";

const api = async (url, data) => {
  const res = await fetch(
    "/api/" + url,
    data
      ? {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify(data),
        }
      : { cache: "no-store" },
  );
  const json = await res.json();
  if (!res.ok)
    throw Error(
      typeof json.detail === "string"
        ? json.detail
        : "Unable to complete request",
    );
  return json;
};
const pretty = (s) =>
  s.replaceAll("_", " ").replace(/^./, (c) => c.toUpperCase());
const money = (v) =>
  v == null
    ? "Custom"
    : "$" + Number(v).toLocaleString("en-US", { maximumFractionDigits: 2 });
const date = (s) =>
  new Date(s).toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
    year: "numeric",
  });
const age = (s) => {
  const h = Math.floor((Date.now() - Date.parse(s)) / 36e5);
  return h < 0
    ? date(s)
    : h < 1
      ? "Just now"
      : h < 24
        ? h + "h ago"
        : Math.floor(h / 24) + "d ago";
};
const display = (k, v) =>
  /(_at|latest)$/.test(k) ? (
    new Date(v).toLocaleString()
  ) : typeof v === "boolean" ? (
    v ? (
      "Yes"
    ) : (
      "No"
    )
  ) : typeof v === "string" && /^https?:\/\/\S+$/.test(v) ? (
    <a href={v} target="_blank" rel="noreferrer">
      {v}
    </a>
  ) : (
    String(v)
  );
const hidden = [
  "owner",
  "provider",
  "buyer",
  "saved",
  "applied",
  "fid",
  "uid",
  "aid",
  "cid",
];
function Facts({ data, summary = false }) {
  const amountFields = [
    "hourly_rate",
    "price",
    "price_or_rate",
    "current_rate_or_total",
    "budget",
    "bid_amount",
    "amount",
    "rate",
    "available_bal",
    "pending_bal",
    "base_amount",
    "client_fee",
    "commission",
    "refund",
    "client_fee_returned",
  ];
  const omitted = [
    "title",
    "display_name",
    "service_name",
    "name",
    "question",
    "action_type",
    "word",
    "job_title",
    "config_key",
  ];

  return (
    <dl>
      {Object.entries(data)
        .filter(
          ([k, v]) =>
            !hidden.includes(k) &&
            v != null &&
            (!summary ||
              (!omitted.includes(k) &&
                !k.endsWith("_id") &&
                !k.endsWith("_no"))),
        )
        .map(([k, v]) => (
          <div key={k}>
            <dt>{pretty(k)}</dt>
            <dd
              className={k.includes("status") || k === "decision" ? "pill" : ""}
            >
              {amountFields.includes(k) ? money(v) : display(k, v)}
            </dd>
          </div>
        ))}
    </dl>
  );
}
const explore = ["Jobs", "Talent", "Services"];
const nav = ["Find work", "Hire talent", "Services"];
const art = {
  Jobs: [
    "Find your next",
    "project.",
    "Search jobs by title, skill, or keyword",
  ],
  Talent: ["Meet your next", "expert.", "Search by name, specialty, or skill"],
  Services: ["Find the right", "service.", "Search for a service or category"],
};
const icons = {
  Dashboard: LayoutDashboard,
  Inbox: MessageSquare,
  Notifications: Bell,
  Wallet,
  Profile: UserRound,
  Proposals: FileText,
  "Saved jobs": Bookmark,
  Meetings: CalendarDays,
  Members: Users,
  Reports: Shield,
  Settings,
  Orders: Layers,
};
function App() {
  const [session, S] = state(null),
    [page, P] = state(decodeURIComponent(location.hash.slice(1)) || "Jobs"),
    [result, R] = state(null),
    [modal, M] = state(null),
    [err, E] = state(""),
    [busy, B] = state(false),
    [toast, T] = state(""),
    [filter, F] = state({}),
    [index, I] = state(0),
    [drawer, D] = state(false),
    [menu, U] = state(false),
    [role, V] = state("Freelancer"),
    [reload, H] = state(0);
  let user = session?.user,
    logged = user?.uid,
    publicPage = explore.includes(page),
    isJobs = ["Jobs", "Saved jobs", "My postings"].includes(page);
  const fail = (e) => E(e.message);
  const refresh = () => H((n) => n + 1);
  const open = (m) => {
    M(m);
    E("");
    U(false);
  };
  function go(p, filters = {}) {
    location.hash = encodeURIComponent(p);
    if (p !== page) R(null);
    P(p);
    F(filters);
    I(0);
    D(false);
    U(false);
    open(null);
    window.scrollTo(0, 0);
  }
  effect(() => {
    const back = () => {
      let p = decodeURIComponent(location.hash.slice(1)) || "Jobs";
      if (p != page) go(p);
    };
    const esc = (e) => {
      if (e.key === "Escape") {
        open(null);
        D(false);
      }
    };
    window.addEventListener("hashchange", back);
    window.addEventListener("keydown", esc);
    return () => {
      window.removeEventListener("hashchange", back);
      window.removeEventListener("keydown", esc);
    };
  }, [page]);
  effect(() => {
    let active = true;
    api("session")
      .then((s) => {
        if (active) {
          S(s);
          if (!(page in s.pages)) go("Jobs");
        }
      })
      .catch(fail);
    return () => (active = false);
  }, [reload]);
  effect(() => {
    let active = true;
    R(null);
    if (session?.pages[page])
      api("page/" + page)
        .then((r) => {
          if (active) R(r);
        })
        .catch(fail);
    return () => (active = false);
  }, [session, page]);
  effect(() => {
    if (toast) {
      let t = setTimeout(() => T(""), 3400);
      return () => clearTimeout(t);
    }
  }, [toast]);
  async function submit(path, data = {}) {
    if (busy) return;
    B(true);
    E("");
    try {
      await api(path, data);
      open(null);
      refresh();
      if (path.startsWith("auth")) {
        S(null);
        go(path === "auth/logout" ? "Jobs" : "Dashboard");
      } else T(path.split("/").at(-1) + " · Saved");
    } catch (e) {
      fail(e);
    } finally {
      B(false);
    }
  }
  const auth = (mode) => open({ mode });
  const perform = (name, fields, item) => {
    if (!logged) return auth("login");
    let path = "action/" + page + "/" + name;
    if (["Save job", "Unsave", "Mark read"].includes(name))
      return submit(path, { key: item?.key });
    open({ name, fields, item, path });
  };
  const set = (k, v) => {
    F((x) => ({ ...x, [k]: v }));
    I(0);
  };
  const items = result?.items || [];
  const categories = [
    ...new Set(items.flatMap(({ data: d }) => d.category?.split(", ") || [])),
  ].sort();
  const amount = (d) => d.budget ?? d.hourly_rate ?? d.price ?? d.amount ?? 0;
  const match = items.filter(
    ({ data: d }) =>
      (!filter.q ||
        Object.values(d)
          .join(" ")
          .toLowerCase()
          .includes(filter.q.trim().toLowerCase())) &&
      (!filter.categories?.length ||
        filter.categories.some((x) => d.category?.split(", ").includes(x))) &&
      (!filter.min || amount(d) >= +filter.min) &&
      (!filter.max || amount(d) <= +filter.max) &&
      (!filter.country || d.country == filter.country) &&
      (!filter.saved || d.saved) &&
      (!filter.key || d[filter.key] == filter.value),
  );
  if (filter.sort)
    match.sort(
      (a, b) => (amount(a.data) - amount(b.data)) * Number(filter.sort),
    );
  const count = Math.ceil(match.length / 8),
    n = Math.min(index, Math.max(0, count - 1));
  async function view(item) {
    open({ item, loading: true });
    try {
      const extra = await api("detail/" + page + "/" + item.key);
      M((x) => (x?.loading && x.item === item ? { item, extra } : x));
    } catch (e) {
      fail(e);
    }
  }
  function controls(item) {
    return Object.entries(item ? item.actions : result?.actions || {}).map(
      ([name, fields], i) => (
        <button
          className={i ? "outline" : "primary"}
          key={name}
          onClick={() => perform(name, fields, item)}
        >
          {name}
        </button>
      ),
    );
  }
  function links(d) {
    let pairs = [];
    const link = (p, key, value) => {
      if (
        session.pages[p] &&
        value != null &&
        p !== page &&
        !pairs.some((x) => x.key === p)
      )
        pairs.push(
          <button
            key={p}
            className="outline"
            onClick={() => go(p, { key, value })}
          >
            {p}
            <ArrowUpRight />
          </button>,
        );
    };
    if (page === "Lists") link("Shortlist", "list_id", d.list_id);
    if (page === "Services" || page === "My services")
      link("Talent", "user_id", d.seller_id);
    if (page === "Offers")
      link("Contracts", "negotiation_id", d.negotiation_id);
    if (page === "Weeks") link("Timesheets", "week_id", d.week_id);
    if (d.service_id) {
      link("Packages", "service_id", d.service_id);
      link("FAQs", "service_id", d.service_id);
    }
    if (d.freelancer_id) link("Talent", "freelancer_id", d.freelancer_id);
    if (page === "Talent") {
      link("Reviews", "subject_id", d.user_id);
      link("Services", "seller_id", d.user_id);
    }
    if (d.job_id) {
      link("Jobs", "job_id", d.job_id);
      link("Proposals", "job_id", d.job_id);
    }
    if (d.proposal_id) link("Offers", "proposal_id", d.proposal_id);
    if (d.contract_id)
      for (let p of [
        "Contracts",
        "Milestones",
        "Weeks",
        "Timesheets",
        "Deliveries",
      ])
        link(p, "contract_id", d.contract_id);
    if (d.order_id) link("Deliveries", "order_id", d.order_id);
    if (d.query_text)
      pairs.push(
        <button key="search" onClick={() => go("Jobs", { q: d.query_text })}>
          Run search
        </button>,
      );
    return pairs;
  }
  function formField(key) {
    const k = key.replace("?", ""),
      d = modal.item?.data || {},
      opts =
        session.options[k] ||
        session.choices[k]?.map((v) => ({ id: v, name: v }));
    let type =
      k === "password" || k === "email"
        ? k
        : k.endsWith("_url")
          ? "url"
          : k.endsWith("_at")
            ? "datetime-local"
            : /(_on|_date|deadline|week_start|effective_from|new_end)$/.test(k)
              ? "date"
              : session.numeric.includes(k) || session.integer.includes(k)
                ? "number"
                : "text";
    const edit = modal.name?.startsWith("Edit") || modal.name === "Rename";
    let attrs = {
      name: k,
      required: !key.endsWith("?"),
      defaultValue: edit
        ? k === "available"
          ? Number(d.availability)
          : (d[k] ?? "")
        : k === "query_text"
          ? filter.q || ""
          : "",
    };
    const long =
      /^(description|cover_letter|body|details|terms|bio|scope_text|feedback|requirements|message_text|comment|reason|work_notes|proposed_terms|notes)$/.test(
        k,
      );
    return (
      <label key={k}>
        {{
          available: "Available (1 = yes, 0 = no)",
          rate: "Hourly rate (USD)",
          method_id: "Demo payment method",
          type:
            page === "Payment methods"
              ? "Display label only · No card details"
              : "Type",
          client_refund_pct: "Client refund (%)",
        }[k] || pretty(k).replace(" id", "")}
        {!attrs.required && " (optional)"}
        {opts ? (
          <select {...attrs}>
            <option value="">Choose…</option>
            {opts.map((o) => (
              <option key={o.id} value={o.id}>
                {o.name}
              </option>
            ))}
          </select>
        ) : long ? (
          <textarea rows="4" {...attrs} />
        ) : (
          <input
            type={type}
            step={session.numeric.includes(k) ? ".01" : undefined}
            min={type === "number" ? 0 : undefined}
            max={
              [
                "rating",
                "communication",
                "quality",
                "professionalism",
                "deadlines",
              ].includes(k)
                ? 5
                : undefined
            }
            minLength={
              k === "password" && modal.mode === "register" ? 8 : undefined
            }
            {...attrs}
          />
        )}
        {opts && !opts.length && (
          <small>
            First add an entry in{" "}
            {
              {
                method_id: "Payment methods",
                job_id: "My postings",
                list_id: "Lists",
              }[k]
            }
            .
          </small>
        )}
      </label>
    );
  }
  const title = (d) =>
    (page === "Wallet" ? "Wallet balance" : null) ||
    (page === "Escrow" ? d.source_type + " #" + d.source_id : null) ||
    (page === "Verification" ? "Verification #" + d.request_id : null) ||
    (page === "Deliveries" ? "Delivery #" + d.submission_id : null) ||
    (page === "Timesheets" ? "Timesheet #" + d.timesheet_id : null) ||
    d.title ||
    d.service_name ||
    d.display_name ||
    d.company_name ||
    d.name ||
    d.subject ||
    d.headline ||
    d.institution ||
    d.content ||
    d.type ||
    d.job_title ||
    d.query_text ||
    d.question ||
    d.action_type ||
    d.reason ||
    d.config_key ||
    d.word ||
    page + " #" + (Object.values(d)[0] ?? "");
  const search = (
    <form
      className="search"
      onSubmit={(e) => {
        e.preventDefault();
        document
          .getElementById("results")
          ?.scrollIntoView({ behavior: "smooth" });
      }}
    >
      <Search />
      <input
        aria-label="Search"
        placeholder={art[page]?.[2] || "Search " + page.toLowerCase()}
        value={filter.q || ""}
        onChange={(e) => set("q", e.target.value)}
      />
      {filter.q && (
        <button
          type="button"
          aria-label="Clear search"
          className="plain"
          onClick={() => set("q", "")}
        >
          <X />
        </button>
      )}
      <button>Search</button>
    </form>
  );
  const error = err && (
    <div role="alert">
      {err}
      <button
        className="plain"
        onClick={() => {
          E("");
          if (!modal) refresh();
        }}
      >
        {modal ? "Dismiss" : "Retry"}
      </button>
    </div>
  );
  if (!session)
    return (
      error || (
        <div className="loading">
          <LoaderCircle />
        </div>
      )
    );
  const actions = modal?.item?.actions;
  const filters = (
    <aside className={"filters " + (drawer ? "shown" : "")}>
      <div className="line">
        <h3>
          <SlidersHorizontal /> Filters
        </h3>
        <button
          className="plain green"
          onClick={() => {
            F({});
            I(0);
          }}
        >
          Clear all
        </button>
      </div>
      <h4>Category</h4>
      {categories.slice(0, filter.more ? undefined : 6).map((x) => (
        <label key={x} className="checkbox">
          <input
            type="checkbox"
            checked={filter.categories?.includes(x) || false}
            onChange={(e) =>
              set(
                "categories",
                e.target.checked
                  ? [...(filter.categories || []), x]
                  : filter.categories.filter((y) => y != x),
              )
            }
          />
          {x}
        </label>
      ))}
      {categories.length > 6 && (
        <button
          className="plain green"
          onClick={() => set("more", !filter.more)}
        >
          {filter.more ? "Show less" : "Show more"}
          <ChevronDown />
        </button>
      )}
      <hr />
      <h4>
        {page === "Talent"
          ? "Hourly rate"
          : page === "Services"
            ? "Price"
            : "Budget"}{" "}
        (USD)
      </h4>
      <div className="range">
        {["min", "max"].map((k) => (
          <input
            key={k}
            type="number"
            min="0"
            placeholder={pretty(k)}
            value={filter[k] || ""}
            onChange={(e) => set(k, e.target.value)}
          />
        ))}
      </div>
      <hr />
      <h4>Location</h4>
      <select
        aria-label="Location"
        value={filter.country || ""}
        onChange={(e) => set("country", e.target.value)}
      >
        <option value="">All countries</option>
        {[...new Set(items.map((x) => x.data.country))].sort().map((x) => (
          <option key={x}>{x}</option>
        ))}
      </select>
      <button className="mobile" onClick={() => D(false)}>
        Show results
      </button>
    </aside>
  );
  function card(item) {
    const d = item.data,
      talent = page === "Talent",
      job = isJobs;
    const mark = d.saved ? "Unsave" : "Save job";
    return (
      <article className="card" key={item.key} onClick={() => view(item)}>
        <div className="line top">
          <div className="meta">
            {talent ? (
              <>
                <div className="avatar">{d.display_name.slice(0, 1)}</div>
                {d.display_name}
              </>
            ) : (
              <>
                <span className="pill">{d.category}</span>
                <span className="time">
                  <Clock3 />
                  {age(d.posted_at || d.created_at)}
                </span>
              </>
            )}
          </div>
          {job && (!logged || user.fid) ? (
            <button
              className={"round " + (d.saved ? "green" : "")}
              title={mark}
              onClick={(e) => {
                e.stopPropagation();
                perform(mark, [], item);
              }}
            >
              <Bookmark fill={d.saved ? "currentColor" : "none"} />
            </button>
          ) : (
            <ArrowUpRight />
          )}
        </div>
        <h3>
          <button className="plain">{talent ? d.headline : d.title}</button>
        </h3>
        <div className="meta">
          <strong>
            {!talent && !job && "From "}
            {money(amount(d))}
            {talent && "/hr"}
          </strong>
          {job ? (
            <>
              <span>Fixed price</span>
              <span className="time">
                <CalendarDays />
                Due {date(d.deadline)}
              </span>
            </>
          ) : (
            d.rating && (
              <span className="time">
                <Star />
                {Number(d.rating).toFixed(1)}
              </span>
            )
          )}
        </div>
        <p>{d.description || d.details || d.bio}</p>
        {d.skills && (
          <div className="tags">
            {d.skills.split(", ").map((x) => (
              <span key={x}>{x}</span>
            ))}
          </div>
        )}
        <footer>
          <span>
            <MapPin />
            {d.country}
          </span>
          {job ? (
            <span>
              <FileText />
              {d.proposals} proposals
            </span>
          ) : (
            <span>{d.availability || d.display_name}</span>
          )}
          <b>
            {d.applied
              ? "Applied"
              : talent
                ? "View profile"
                : job
                  ? "View job"
                  : "View service"}{" "}
            <ArrowUpRight />
          </b>
        </footer>
      </article>
    );
  }

  const dashboard = page === "Dashboard" || page === "Statistics";
  const details = modal?.item?.data;
  const signup = modal?.mode === "register";
  return (
    <>
      <header>
        <div className="wrap line">
          <button className="plain brand" onClick={() => go("Jobs")}>
            <svg viewBox="0 0 42 38">
              <path
                d="M5 9v11a10 10 0 0 0 20 0V4m-11 7a10 10 0 1 0 0 20M25 23q5 15 12-12"
                stroke="currentColor"
                strokeWidth="6.5"
                strokeLinecap="round"
                fill="none"
              />
            </svg>
            DownWork
          </button>
          <nav>
            {explore.map((p, i) => (
              <button
                className={"plain " + (page === p ? "active" : "")}
                key={p}
                onClick={() => go(p)}
              >
                {nav[i]}
              </button>
            ))}
            {logged ? (
              <button className="plain" onClick={() => go("Dashboard")}>
                Dashboard
              </button>
            ) : null}
          </nav>
          <div className="buttons">
            {logged ? (
              <>
                <button
                  className="plain desktop"
                  title="Inbox"
                  onClick={() => go("Inbox")}
                >
                  <MessageSquare />
                </button>
                <button
                  className="plain"
                  title="Notifications"
                  onClick={() => go("Notifications")}
                >
                  <Bell />
                  {user.unread > 0 && <sup>{user.unread}</sup>}
                </button>
                <button className="avatar" onClick={() => U(!menu)}>
                  {user.display_name[0]}
                </button>
              </>
            ) : (
              <>
                <button className="plain" onClick={() => auth("login")}>
                  Log in
                </button>
                <button onClick={() => auth("register")}>
                  Sign up
                  <ArrowUpRight />
                </button>
              </>
            )}
            <button
              className="plain mobile"
              aria-label="Menu"
              onClick={() => U(!menu)}
            >
              <Menu />
            </button>
          </div>
          {menu && (
            <div className="dropdown">
              {logged ? (
                <>
                  <b>{user.display_name}</b>
                  <small>{user.role}</small>
                </>
              ) : null}
              {[
                ...explore,
                ...(logged
                  ? [
                      "Dashboard",
                      "Profile",
                      "Inbox",
                      "Notifications",
                      ...(user.aid ? ["Statistics"] : ["Wallet"]),
                    ]
                  : []),
              ].map((p) => (
                <button key={p} className="plain" onClick={() => go(p)}>
                  {p}
                </button>
              ))}
              {logged ? (
                <button className="plain" onClick={() => submit("auth/logout")}>
                  <LogOut />
                  Log out
                </button>
              ) : null}
            </div>
          )}
        </div>
      </header>
      <main className="wrap">
        {!modal && error}
        {publicPage && (
          <section className="hero">
            <div>
              <h1>
                {art[page][0]} <em>{art[page][1]}</em>
              </h1>
              {search}
              <div className="popular">
                Popular:
                {session.options.skill_id
                  .filter((o) =>
                    items.some(({ data: d }) =>
                      (d.skills || d.details || "").includes(o.name),
                    ),
                  )
                  .sort(
                    (a, b) =>
                      items.filter(({ data: d }) =>
                        (d.skills || d.details || "").includes(b.name),
                      ).length -
                      items.filter(({ data: d }) =>
                        (d.skills || d.details || "").includes(a.name),
                      ).length,
                  )
                  .slice(0, 4)
                  .map((x) => (
                    <button key={x.id} onClick={() => set("q", x.name)}>
                      {x.name}
                    </button>
                  ))}
              </div>
            </div>
            <img src="/work.svg" alt="" />
          </section>
        )}
        <div
          className={"layout " + (!publicPage && !logged ? "single" : "")}
          id="results"
        >
          {publicPage ? (
            filters
          ) : logged ? (
            <aside className="workspace">
              <div className="person">
                <div className="avatar">{user.display_name[0]}</div>
                <div>
                  <b>{user.display_name}</b>
                  <small>{user.role}</small>
                </div>
              </div>
              {[
                "Home",
                "Work",
                "Connect",
                "Money",
                "Account",
                "Support",
                "Manage",
                "Explore",
              ].map((g) => (
                <React.Fragment key={g}>
                  {Object.values(session.pages).includes(g) && <h5>{g}</h5>}
                  {Object.entries(session.pages)
                    .filter(([p, group]) => g === group)
                    .map(([p]) => {
                      let Icon = icons[p] || ChevronRight;
                      return (
                        <button
                          key={p}
                          className={"plain " + (page === p ? "selected" : "")}
                          onClick={() => go(p)}
                        >
                          <Icon />
                          {p}
                        </button>
                      );
                    })}
                </React.Fragment>
              ))}
              <button className="plain" onClick={() => submit("auth/logout")}>
                <LogOut /> Log out
              </button>
            </aside>
          ) : null}
          <section className="results">
            {logged && !publicPage ? (
              <select
                className="mobile switch"
                value={page}
                onChange={(e) => go(e.target.value)}
              >
                {Object.keys(session.pages).map((p) => (
                  <option key={p}>{p}</option>
                ))}
              </select>
            ) : null}
            <div className="line bar">
              <h2>
                {publicPage
                  ? {
                      Jobs: "Available jobs",
                      Services: "Explore services",
                      Talent: "Freelancers",
                    }[page]
                  : page}
                {result && !dashboard && <small>{match.length}</small>}
              </h2>
              <div className="buttons">
                {publicPage ? (
                  <>
                    <button
                      className="outline mobile"
                      onClick={() => D(!drawer)}
                    >
                      <SlidersHorizontal /> Filters
                    </button>
                    <label className="sort">
                      <span>Sort by</span>
                      <select
                        value={filter.sort || ""}
                        onChange={(e) => set("sort", e.target.value)}
                      >
                        <option value="">Newest</option>
                        <option value="-1">Highest price</option>
                        <option value="1">Lowest price</option>
                      </select>
                    </label>
                  </>
                ) : (
                  <button className="outline" title="Refresh" onClick={refresh}>
                    <RefreshCw />
                  </button>
                )}
              </div>
            </div>
            {publicPage && user.cid && page === "Jobs" ? (
              <button className="space" onClick={() => go("My postings")}>
                <Plus />
                Post a job
              </button>
            ) : null}
            {!dashboard && !publicPage && (
              <div className="tools">
                {search}
                {controls()}
                {filter.key && (
                  <button className="outline" onClick={() => F({})}>
                    Show all <X />
                  </button>
                )}
              </div>
            )}
            {filter.key && publicPage && (
              <button className="outline space" onClick={() => F({})}>
                Show all <X />
              </button>
            )}
            {page === "Preferences" && (
              <p>
                For in-app alerts, use channel Web with type Message, DownWork
                or Announcement. External delivery is unavailable.
              </p>
            )}
            {page === "Requests" && user.cid && (
              <p>
                Quoted offers are available under Packages. Open Details to see
                matching packages.
              </p>
            )}
            {page === "Offers" && (
              <p>
                Compare versions in Details. After acceptance, open Contracts to
                fund milestones or hourly work.
              </p>
            )}
            {page === "Contracts" && (
              <p>
                Open Details for milestones, weeks and deliveries. Clients can
                fund fixed work from Milestones.
              </p>
            )}
            {page === "Wallet" && (
              <p>
                Simulated USD payments only. Add a demo payment method before
                withdrawing.
              </p>
            )}
            {!result ? (
              <div className="loading">
                <LoaderCircle />
              </div>
            ) : dashboard ? (
              <>
                <div className="welcome">
                  <h2>Welcome, {user.display_name.split(" ")[0]}</h2>
                  <p>{user.role} workspace</p>
                  <div className="buttons">
                    {user.cid ? (
                      <button onClick={() => go("My postings")}>
                        My postings
                      </button>
                    ) : user.fid ? (
                      <button onClick={() => go("Jobs")}>Find work</button>
                    ) : (
                      <button onClick={() => go("Statistics")}>
                        Platform statistics
                      </button>
                    )}
                    <button className="outline" onClick={() => go("Inbox")}>
                      Inbox
                    </button>
                  </div>
                </div>
                <div className="stats">
                  {Object.entries({
                    ...session.counts,
                    ...(user.aid && page === "Dashboard" ? {} : items[0]?.data),
                    ...(user.aid ? {} : { balance: money(user.balance) }),
                    unread: user.unread,
                  })
                    .filter(
                      ([k]) =>
                        !(
                          (user.fid && k === "postings") ||
                          (user.cid && k === "saved_jobs")
                        ),
                    )
                    .map(([k, v]) => {
                      let dest =
                        {
                          balance: "Wallet",
                          unread: "Notifications",
                          active_orders: "Orders",
                          active_contracts: "Contracts",
                          saved_jobs: "Saved jobs",
                          postings: "My postings",
                          open_reports: "Reports",
                          held_usd: "Escrow",
                        }[k] || pretty(k);
                      return (
                        <button
                          key={k}
                          disabled={!session.pages[dest]}
                          onClick={() => go(dest)}
                        >
                          {pretty(k)}
                          <b>{v}</b>
                        </button>
                      );
                    })}
                </div>
              </>
            ) : !match.length ? (
              <div className="empty">
                <Inbox />
                <h3>No results yet</h3>
                {Object.keys(filter).length > 0 && (
                  <button onClick={() => F({})}>Reset filters</button>
                )}
              </div>
            ) : (
              match.slice(n * 8, n * 8 + 8).map((item) =>
                publicPage || isJobs ? (
                  card(item)
                ) : (
                  <article className="card record" key={item.key}>
                    <div className="line">
                      <h3>
                        <button className="plain" onClick={() => view(item)}>
                          {title(item.data)}
                        </button>
                      </h3>
                      <button
                        className="plain green"
                        onClick={() => view(item)}
                      >
                        Details <ArrowUpRight />
                      </button>
                    </div>
                    <Facts data={item.data} summary />
                    <div className="buttons">
                      {page === "Inbox" && (
                        <button onClick={() => view(item)}>Read thread</button>
                      )}
                      {controls(item)}
                      {!logged && page === "Packages" && (
                        <button onClick={() => auth("login")}>
                          Log in to order
                        </button>
                      )}
                    </div>
                  </article>
                ),
              )
            )}
            {count > 1 && (
              <div className="pager">
                <button
                  className="outline"
                  disabled={!n}
                  onClick={() => {
                    I(n - 1);
                    scrollTo(0, 0);
                  }}
                >
                  <ChevronLeft />
                  Prev
                </button>
                {n + 1} / {count}
                <button
                  className="outline"
                  disabled={n + 1 >= count}
                  onClick={() => {
                    I(n + 1);
                    scrollTo(0, 0);
                  }}
                >
                  Next
                  <ChevronRight />
                </button>
              </div>
            )}
          </section>
        </div>
      </main>
      {modal && (
        <div
          className="overlay"
          onMouseDown={(e) => {
            if (e.target === e.currentTarget && !busy) open(null);
          }}
        >
          <section role="dialog" aria-modal="true" className="dialog">
            <div className="line">
              <h2>
                {modal.mode
                  ? signup
                    ? "Join DownWork"
                    : "Welcome back"
                  : modal.name || title(details)}
              </h2>
              <button
                className="round"
                aria-label="Close"
                onClick={() => open(null)}
              >
                <X />
              </button>
            </div>
            {modal.mode ? (
              <>
                <form
                  onSubmit={(e) => {
                    e.preventDefault();
                    submit("auth/" + modal.mode, {
                      ...Object.fromEntries(new FormData(e.target)),
                      role,
                    });
                  }}
                >
                  {signup && (
                    <label>
                      Account type
                      <select value={role} onChange={(e) => V(e.target.value)}>
                        <option>Freelancer</option>
                        <option>Client</option>
                      </select>
                    </label>
                  )}
                  {(signup
                    ? [
                        "name",
                        "city",
                        "country",
                        ...(role === "Client"
                          ? ["industry"]
                          : ["headline", "rate"]),
                        "email",
                        "password",
                      ]
                    : ["email", "password"]
                  ).map(formField)}
                  <button disabled={busy}>
                    {signup ? "Create account" : "Log in"}
                    <ArrowRight />
                  </button>
                </form>
                <button
                  className="plain green"
                  onClick={() => auth(signup ? "login" : "register")}
                >
                  {signup
                    ? "Already registered? Log in"
                    : "New to DownWork? Sign up"}
                </button>
                {!signup && !!session.demo.length && (
                  <>
                    <hr />
                    <h4>Explore a demo account</h4>
                    {session.demo.map((d) => (
                      <button
                        className="outline demo"
                        disabled={busy}
                        key={d.user_id}
                        onClick={() =>
                          submit("auth/demo", { user_id: d.user_id })
                        }
                      >
                        {d.display_name}
                        <small>{d.role}</small>
                      </button>
                    ))}
                  </>
                )}
              </>
            ) : modal.name ? (
              <form
                onSubmit={(e) => {
                  e.preventDefault();
                  submit(modal.path, {
                    ...Object.fromEntries(new FormData(e.target)),
                    key: modal.item?.key,
                  });
                }}
              >
                {details && <p>{title(details)}</p>}
                {modal.fields.map(formField)}
                {[
                  "Fund milestone",
                  "Fund week",
                  "Order package",
                  "Accept offer",
                ].includes(modal.name) && (
                  <small>
                    Funding debits the client wallet including the applicable
                    platform fee. All payments are simulated.
                  </small>
                )}
                <button disabled={busy}>
                  {busy ? "Saving…" : "Confirm " + modal.name.toLowerCase()}
                </button>
              </form>
            ) : (
              <>
                <div className="buttons">
                  {controls(modal.item)}
                  {links(details)}
                  {!logged && (
                    <button onClick={() => auth("login")}>
                      Log in to continue
                    </button>
                  )}
                </div>
                <Facts data={details} />
                {modal.loading && (
                  <div className="loading">
                    <LoaderCircle />
                  </div>
                )}
                {Object.entries(modal.extra || {}).map(([k, entries]) => (
                  <React.Fragment key={k}>
                    <h3>{k}</h3>
                    {entries.length ? (
                      entries.map((r, i) => (
                        <div
                          className={
                            "note " +
                            (k === "Thread" && r.sender_id === user.uid
                              ? "sent"
                              : "")
                          }
                          key={i}
                        >
                          {k === "Thread" ? (
                            <>
                              <small>
                                {r.display_name} ·{" "}
                                {display("sent_at", r.sent_at)} · #
                                {r.message_id}
                              </small>
                              <p>{r.body}</p>
                              {r.attachments &&
                                display("attachments", r.attachments)}
                            </>
                          ) : (
                            <Facts data={r} />
                          )}
                        </div>
                      ))
                    ) : (
                      <small>No entries yet</small>
                    )}
                  </React.Fragment>
                ))}
              </>
            )}
            {error}
          </section>
        </div>
      )}
      {toast && (
        <div role="status">
          <Check />
          {toast}
        </div>
      )}
    </>
  );
}
createRoot(document.getElementById("root")).render(<App />);
