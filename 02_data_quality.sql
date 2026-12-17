//select all duplicate events and display them in table
select *
from AI_ADOPTION.RAW.TOOL_EVENTS
qualify count(*) over (partition by event_id) > 1
order by event_id;

//return number of duplicate events
select count(*)          as duplicated_event_ids,
       sum(n)            as rows_involved,
       sum(n) - count(*) as extra_rows
from (
    select event_id, count(*) as n
    from AI_ADOPTION.RAW.TOOL_EVENTS
    group by event_id
    having count(*) > 1
);

// return events for employees who dont exist //
select t.*
from AI_ADOPTION.RAW.TOOL_EVENTS t
where not exists (
    select 1 from AI_ADOPTION.RAW.EMPLOYEES e
    where e.employee_id = t.employee_id
)
order by t.employee_id;

//return employees who are missing a department
select *
from AI_ADOPTION.RAW.EMPLOYEES
where department is null
order by employee_id;

//return impossible agent conversations (negative handle time or both resolved and escalated)
select *,
       case when resolved and escalated then 'resolved_and_escalated'
            when handle_seconds < 0     then 'negative_handle_seconds'
       end as issue
from AI_ADOPTION.RAW.AGENT_CONVERSATIONS
where (resolved and escalated)
   or handle_seconds < 0
order by issue, conversation_id;

