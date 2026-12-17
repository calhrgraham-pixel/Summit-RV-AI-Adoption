// AI adoption metrics. All views read from the clean views in AI_ADOPTION.ANALYTICS.
// Weeks start on Monday. Rates are fractions from 0 to 1.

// M_WAU: Weekly active users = distinct employees who used a tool at least once that week, per tool.
create or replace view AI_ADOPTION.ANALYTICS.M_WAU as
select event_week, tool, count(distinct employee_id) as wau
from AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS
group by event_week, tool;

// M_ADOPTION_BY_DEPT: Adoption rate = % of a department's headcount who have ever used the AI Assistant.
// The LEFT JOIN from employees, with the tool filter in ON, keeps departments that have zero usage.
create or replace view AI_ADOPTION.ANALYTICS.M_ADOPTION_BY_DEPT as
select e.department,
       count(distinct e.employee_id) as headcount,
       count(distinct t.employee_id) as ai_assistant_users,
       round(count(distinct t.employee_id) / count(distinct e.employee_id), 4) as adoption_rate
from AI_ADOPTION.ANALYTICS.CLEAN_EMPLOYEES e
left join AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS t
  on t.employee_id = e.employee_id
 and t.tool = 'AI Assistant'
group by e.department;

// M_USAGE_FREQUENCY: Usage frequency = total events / distinct active users, per week and tool.
create or replace view AI_ADOPTION.ANALYTICS.M_USAGE_FREQUENCY as
select event_week, tool,
       count(*) as events,
       count(distinct employee_id) as active_users,
       round(count(*) / count(distinct employee_id), 2) as uses_per_active_user
from AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS
group by event_week, tool;

// M_TOP_USE_CASES: Use case share = a use case's uses / all uses of that tool.
create or replace view AI_ADOPTION.ANALYTICS.M_TOP_USE_CASES as
select tool, use_case,
       count(*) as uses,
       round(count(*) / sum(count(*)) over (partition by tool), 4) as share_of_tool_uses
from AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS
group by tool, use_case;

// M_RETENTION: Retention at week N = of users whose first active week was one of the first 2 weeks of data,
// the % active again exactly N weeks after their first week. Covers all tools.
create or replace view AI_ADOPTION.ANALYTICS.M_RETENTION as
with first_week as (
    select employee_id, min(event_week) as first_week
    from AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS
    group by employee_id
),
cohort as (
    select * from first_week
    where first_week < dateadd(week, 2, (select min(event_week) from AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS))
),
activity as (
    select distinct c.employee_id,
           datediff(week, c.first_week, t.event_week) as weeks_since_start
    from cohort c
    join AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS t on t.employee_id = c.employee_id
)
select weeks_since_start,
       count(distinct employee_id) as active_users,
       (select count(*) from cohort) as cohort_size,
       round(count(distinct employee_id) / (select count(*) from cohort), 4) as retention_rate
from activity
group by weeks_since_start;

// M_AGENT_SCORECARD: Per agent: conversations; resolution rate = resolved / all; escalation rate = escalated / all;
// avg CSAT (NULL scores excluded); cost per resolution = total cost / resolved conversations.
create or replace view AI_ADOPTION.ANALYTICS.M_AGENT_SCORECARD as
select agent,
       count(*) as conversations,
       round(count_if(resolved) / count(*), 4) as resolution_rate,
       round(count_if(escalated) / count(*), 4) as escalation_rate,
       round(avg(csat_score), 2) as avg_csat,
       round(sum(cost_usd) / nullif(count_if(resolved), 0), 4) as cost_per_resolution
from AI_ADOPTION.ANALYTICS.CLEAN_CONVERSATIONS
group by agent;

// M_WEEKLY_RESOLUTION: Weekly resolution rate = resolved / all conversations, per agent per week.
create or replace view AI_ADOPTION.ANALYTICS.M_WEEKLY_RESOLUTION as
select conv_week, agent,
       count(*) as conversations,
       round(count_if(resolved) / count(*), 4) as resolution_rate
from AI_ADOPTION.ANALYTICS.CLEAN_CONVERSATIONS
group by conv_week, agent;

// M_ROI_ESTIMATE: Estimated savings over the full period = (resolved bot conversations x $6.50)
// + (AI Assistant uses x 5 min / 60 x $30/hr). Net savings also subtracts bot running cost (cost_usd).
// Assumptions: a resolved conversation avoids one human-handled contact (~8 min of a rep's time) worth $6.50;
// each AI Assistant use saves 5 minutes at $30/hr. Sales Copilot has no stated time saving, so it is excluded.
// Bot savings come from conversation outcomes, not from employee AI usage. The assumption values are in the
// assumptions CTE; change them there.
create or replace view AI_ADOPTION.ANALYTICS.M_ROI_ESTIMATE as
with assumptions as (
    select 6.50 as value_per_resolved_conv_usd,
           5    as minutes_saved_per_ai_assistant_use,
           30   as employee_hourly_rate_usd
),
bot as (
    select count_if(resolved) as resolved_conversations, sum(cost_usd) as bot_cost_usd
    from AI_ADOPTION.ANALYTICS.CLEAN_CONVERSATIONS
),
assistant as (
    select count(*) as ai_assistant_uses
    from AI_ADOPTION.ANALYTICS.CLEAN_TOOL_EVENTS
    where tool = 'AI Assistant'
)
select a.*,
       b.resolved_conversations,
       round(b.resolved_conversations * a.value_per_resolved_conv_usd, 2) as bot_gross_savings_usd,
       round(b.bot_cost_usd, 2) as bot_cost_usd,
       s.ai_assistant_uses,
       round(s.ai_assistant_uses * a.minutes_saved_per_ai_assistant_use / 60, 1) as ai_assistant_hours_saved,
       round(s.ai_assistant_uses * a.minutes_saved_per_ai_assistant_use / 60 * a.employee_hourly_rate_usd, 2) as ai_assistant_savings_usd,
       round(b.resolved_conversations * a.value_per_resolved_conv_usd
             + s.ai_assistant_uses * a.minutes_saved_per_ai_assistant_use / 60 * a.employee_hourly_rate_usd, 2) as total_gross_savings_usd,
       round(b.resolved_conversations * a.value_per_resolved_conv_usd
             + s.ai_assistant_uses * a.minutes_saved_per_ai_assistant_use / 60 * a.employee_hourly_rate_usd
             - b.bot_cost_usd, 2) as total_net_savings_usd
from assumptions a cross join bot b cross join assistant s;
