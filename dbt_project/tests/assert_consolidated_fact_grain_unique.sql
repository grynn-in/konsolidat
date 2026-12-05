-- konsol#607 KA3 (Deepak Pai, 27 Nov 2026): gold_consolidated_fact has one row per
-- (data_area_id, fiscal_year, fiscal_period, main_account). A duplicate key would double
-- a balance in every K.EPM read that sums the table. Returns each duplicated key with its count.
{{ config(severity='error') }}

select
    data_area_id,
    fiscal_year,
    fiscal_period,
    main_account,
    count() as row_count
from {{ ref('gold_consolidated_fact') }}
group by data_area_id, fiscal_year, fiscal_period, main_account
having count() > 1
