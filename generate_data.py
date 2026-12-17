"""Generates fake AI-usage data for "Summit RV", a made-up RV dealer chain.
Run: python3 generate_data.py   (writes data/*.csv). Seeded, so output is repeatable.

Patterns baked in (what the analysis should discover):
  * Adoption varies a lot by department (IT/Marketing high, Finance/Parts low).
  * Weekly usage falls off after week 3 for many users, then levels out.
  * Sales Copilot is only rolled out to Sales.
  * The Ranger service bot gets a prompt update on 2026-10-19; resolution rate jumps after it.
  * Parts Finder agent escalates a lot and costs more per resolution.
Messy rows baked in (for the data-quality step):
  * ~1% exact duplicate tool events (same event_id repeated).
  * 6 employees with a blank department.
  * ~25 tool events whose employee_id is not in employees.csv.
  * Some blank use_case values.
  * ~40 conversations marked BOTH resolved and escalated (contradiction).
  * A few conversations with negative handle_seconds.
"""
import csv, random, os
from datetime import datetime, timedelta, date

random.seed(2027)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
os.makedirs(OUT, exist_ok=True)

START = date(2026, 9, 7)   # Monday, rollout day
WEEKS = 13                 # through 2026-12-06
PROMPT_UPDATE = date(2026, 10, 19)

DEPTS = {  # dept: (headcount, adoption prob for AI Assistant, base weekly uses if active)
    "Sales":      (95, 0.62, 6),
    "Service":    (80, 0.55, 5),
    "Parts":      (45, 0.22, 3),
    "Finance":    (35, 0.14, 3),
    "Marketing":  (25, 0.84, 9),
    "IT":         (30, 0.90, 11),
    "HR":         (20, 0.45, 4),
    "Operations": (60, 0.33, 4),
}
LOCATIONS = ["Chicago HQ", "Lincolnshire", "Denver", "Phoenix", "Dallas", "Nashville", "Orlando"]
LOC_WEIGHTS = [0.22, 0.14, 0.13, 0.14, 0.13, 0.12, 0.12]
ROLES = {
    "Sales": ["Sales Associate", "Sales Manager"], "Service": ["Service Technician", "Service Advisor"],
    "Parts": ["Parts Specialist"], "Finance": ["Finance Analyst", "F&I Manager"],
    "Marketing": ["Marketing Specialist"], "IT": ["IT Analyst", "Software Engineer"],
    "HR": ["HR Generalist"], "Operations": ["Operations Coordinator", "Store Manager"],
}
USE_CASES = {
    "AI Assistant": [("Drafting emails", 30), ("Summarizing documents", 22), ("Writing SQL / formulas", 10),
                     ("Research / Q&A", 18), ("Meeting notes", 12), ("Translating", 3), ("Other", 5)],
    "Sales Copilot": [("Customer follow-up drafts", 40), ("Inventory lookup", 30), ("Financing scenarios", 18),
                      ("Trade-in estimate", 12)],
}
DEPT_USE_BOOST = {"IT": "Writing SQL / formulas", "Marketing": "Drafting emails", "HR": "Summarizing documents"}

def pick(weighted):
    items, w = zip(*weighted)
    return random.choices(items, weights=w)[0]

def rand_ts(d):
    # business-hours-ish timestamp on day d
    h = min(19, max(7, int(random.gauss(12.5, 2.6))))
    return datetime(d.year, d.month, d.day, h, random.randint(0, 59), random.randint(0, 59))

# ---------- employees ----------
employees = []
n = 1
for dept, (hc, _, _) in DEPTS.items():
    for _ in range(hc):
        employees.append({
            "employee_id": f"E{n:04d}", "department": dept,
            "location": random.choices(LOCATIONS, LOC_WEIGHTS)[0],
            "role": random.choice(ROLES[dept]),
        })
        n += 1
for e in random.sample(employees, 6):
    e["_true_dept"] = e["department"]
    e["department"] = ""            # messy: missing department
with open(f"{OUT}/employees.csv", "w", newline="") as f:
    w = csv.DictWriter(f, ["employee_id", "department", "location", "role"], extrasaction="ignore")
    w.writeheader(); w.writerows(employees)

# ---------- tool events ----------
events = []
eid = 1
def week_active_prob(week, persona):
    # Novelty spike weeks 0-2, drop-off after week 3, then plateau.
    if persona == "power":   curve = [1, .97, .95, .9, .88, .87, .86, .86, .85, .85, .84, .84, .84]
    elif persona == "fader": curve = [1, .85, .7, .4, .25, .18, .14, .12, .1, .1, .09, .08, .08]
    else:                    curve = [1, .9, .8, .62, .55, .52, .5, .5, .49, .48, .48, .47, .47]
    return curve[week]

for e in employees:
    dept = e.get("_true_dept", e["department"])
    hc, p_adopt, base = DEPTS[dept]
    tools = []
    if random.random() < p_adopt:
        tools.append("AI Assistant")
    if dept == "Sales" and random.random() < 0.74:
        tools.append("Sales Copilot")
    for tool in tools:
        start_week = min(WEEKS - 1, int(abs(random.gauss(0, 1.6))))   # most start early, some late
        persona = random.choices(["power", "steady", "fader"], [0.25, 0.4, 0.35])[0]
        if dept in ("Finance", "Parts"):
            persona = random.choices(["power", "steady", "fader"], [0.1, 0.3, 0.6])[0]
        for wk in range(start_week, WEEKS):
            if random.random() > week_active_prob(wk - start_week, persona):
                continue
            uses = max(1, int(random.gauss(base * (1.3 if persona == "power" else 1), base * 0.4)))
            for _ in range(uses):
                d = START + timedelta(weeks=wk, days=random.choices(range(7), [20, 20, 20, 20, 17, 2, 1])[0])
                uc = pick(USE_CASES[tool])
                if tool == "AI Assistant" and dept in DEPT_USE_BOOST and random.random() < 0.25:
                    uc = DEPT_USE_BOOST[dept]
                if random.random() < 0.015:
                    uc = ""              # messy: blank use case
                events.append([f"T{eid:06d}", e["employee_id"], tool, rand_ts(d).strftime("%Y-%m-%d %H:%M:%S"), uc])
                eid += 1

# messy: orphan employee ids
for _ in range(25):
    d = START + timedelta(days=random.randint(0, WEEKS * 7 - 1))
    events.append([f"T{eid:06d}", f"E{random.randint(9000, 9999)}", "AI Assistant",
                   rand_ts(d).strftime("%Y-%m-%d %H:%M:%S"), pick(USE_CASES["AI Assistant"])])
    eid += 1
# messy: exact duplicates (~1%)
dups = random.sample(events, len(events) // 100)
events.extend([list(x) for x in dups])
events.sort(key=lambda r: r[3])
with open(f"{OUT}/tool_events.csv", "w", newline="") as f:
    w = csv.writer(f); w.writerow(["event_id", "employee_id", "tool", "event_ts", "use_case"]); w.writerows(events)

# ---------- agent conversations ----------
AGENTS = {  # agent: (daily volume, base resolution, cost per conversation usd, avg handle sec)
    "Ranger (Customer Service Bot)": (110, 0.58, 0.042, 210),
    "Parts Finder":                  (35, 0.47, 0.065, 260),
    "Booking Assistant":             (45, 0.74, 0.031, 150),
}
convs = []
cid = 1
for day in range(WEEKS * 7):
    d = START + timedelta(days=day)
    weekend = d.weekday() >= 5
    for agent, (vol, res, cost, hsec) in AGENTS.items():
        v = int(random.gauss(vol * (0.6 if weekend else 1) * (1 + day / 300), vol * 0.12))
        for _ in range(max(0, v)):
            r = res
            if agent.startswith("Ranger") and d >= PROMPT_UPDATE:
                r = 0.71
            resolved = random.random() < r
            escalated = (not resolved) and random.random() < 0.82
            abandoned = (not resolved) and (not escalated)
            handle = max(20, int(random.gauss(hsec * (1.4 if escalated else 1), hsec * 0.35)))
            c = round(cost * (handle / hsec) + (0.01 if escalated else 0), 4)
            if resolved:
                csat = random.choices([5, 4, 3, 2, 1], [45, 32, 13, 6, 4])[0]
            elif escalated:
                csat = random.choices([5, 4, 3, 2, 1], [10, 20, 30, 22, 18])[0]
            else:
                csat = random.choices([5, 4, 3, 2, 1], [3, 7, 20, 30, 40])[0]
            if random.random() < 0.55:
                csat = ""                 # most users skip the survey
            ts = datetime(d.year, d.month, d.day, random.randint(0, 23), random.randint(0, 59), random.randint(0, 59))
            convs.append([f"C{cid:06d}", agent, ts.strftime("%Y-%m-%d %H:%M:%S"),
                          random.choices(["web", "sms", "app"], [60, 25, 15])[0],
                          str(resolved).upper(), str(escalated).upper(), csat, handle, c])
            cid += 1
# messy: contradictions and negative handle times
for row in random.sample(convs, 40):
    row[4] = "TRUE"; row[5] = "TRUE"
for row in random.sample(convs, 8):
    row[7] = -row[7]
with open(f"{OUT}/agent_conversations.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["conversation_id", "agent", "started_at", "channel", "resolved", "escalated",
                "csat_score", "handle_seconds", "cost_usd"])
    w.writerows(convs)

print(f"employees={len(employees)} tool_events={len(events)} conversations={len(convs)}")
