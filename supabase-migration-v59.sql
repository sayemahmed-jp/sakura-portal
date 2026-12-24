-- v59 · correction to v58 (the director's wording: "only the salary section should be hidden from the deputy")
-- The deputy director and other office admins again see every expense, so profit, reports and
-- office cash stay complete. In the portal, salaries show to them only as one total line per month
-- ("কে কত পেলেন শুধু পরিচালকরা দেখেন"). The salary list itself (rates, people) stays director-only,
-- and salary changes stay out of their activity log.
drop policy if exists "salary only directors" on public.expenses;
select 'SAKURA_V59_OK' as result;
