//clean views
create or replace view AI_ADOPTION.ANALYTICS.CLEAN_EMPLOYEES as
select employee_id,
       coalesce(department, 'Unknown') as department,
       location,
       role
from AI_ADOPTION.RAW.EMPLOYEES;

create or replace view AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS as
select t.event_id,
       t.employee_id,
       t.tool,
       t.event_ts,
       t.use_case,
       date_trunc('week', t.event_ts)::date as event_week,
       e.department,
       e.location
from AI_ADOPTION.RAW.TOOL_EVENTS t
join AI_ADOPTION.ANALYTICS.CLEAN_EMPLOYEES e   -- inner join drops orphans
  on t.employee_id = e.employee_id
qualify row_number() over (partition by t.event_id order by t.event_ts) = 1;

create or replace view AI_ADOPTION.ANALYTICS.CLEAN_CONVERSATIONS as
select *,
       date_trunc('week', started_at)::date as conv_week
from AI_ADOPTION.RAW.AGENT_CONVERSATIONS
where not (coalesce(resolved, false) and coalesce(escalated, false))
  and (handle_seconds >= 0 or handle_seconds is null);