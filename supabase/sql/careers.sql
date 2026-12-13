
DROP FUNCTION IF EXISTS get_careers;
DROP FUNCTION IF EXISTS upsert_careers CASCADE; 

SELECT pg_stat_clear_snapshot();

CREATE OR REPLACE FUNCTION get_careers(
    p_id UUID[] DEFAULT NULL,
    p_status VARCHAR[] DEFAULT NULL,
    p_department VARCHAR[] DEFAULT NULL,
    p_location VARCHAR[] DEFAULT NULL,
    p_type VARCHAR[] DEFAULT NULL,
    p_salary_min NUMERIC DEFAULT NULL,
    p_salary_max NUMERIC DEFAULT NULL,
    p_date_add_from TIMESTAMPTZ DEFAULT NULL,
    p_date_add_to TIMESTAMPTZ DEFAULT NULL,
    p_date_publish_from TIMESTAMPTZ DEFAULT NULL,
    p_date_publish_to TIMESTAMPTZ DEFAULT NULL,
    p_date_close_from TIMESTAMPTZ DEFAULT NULL,
    p_date_close_to TIMESTAMPTZ DEFAULT NULL,
    p_add_by UUID[] DEFAULT NULL,
    p_search_text TEXT DEFAULT NULL,
    p_per_page INT DEFAULT 1000,
    p_page INT DEFAULT 1,
    p_order_by TEXT DEFAULT 'date_add.DESC'
)
RETURNS SETOF careers_response_type
LANGUAGE sql
STABLE
AS $$
    SELECT
        c.id,
        c.title,
        c.status::VARCHAR(50),
        c.department::VARCHAR(50),
        c.location,
        c.type::VARCHAR(50),
        c.description,
        c.requirement,
        c.vacancies,
        c.salary_min::NUMERIC(12, 2),
        c.salary_max::NUMERIC(12, 2),
        c.salary_type::VARCHAR(50),
        c.currency::VARCHAR(3),
        c.is_undisclosed::BOOLEAN,
        c.internal_note,
        c.date_add,
        c.date_publish,
        c.date_edit,
        c.date_close,
        c.add_by,
        c.publish_by,
        c.edit_by,
        c.close_by,
        c.metadata

    FROM careers c

    WHERE
        (p_id IS NULL OR c.id = ANY(p_id))
        AND (p_status IS NULL OR c.status::VARCHAR = ANY(p_status))
        AND (p_department IS NULL OR c.department::VARCHAR = ANY(p_department))
        AND (p_location IS NULL OR c.location = ANY(p_location))
        AND (p_type IS NULL OR c.type::VARCHAR = ANY(p_type))
        AND (
            p_search_text IS NULL
            OR c.title ILIKE '%' || p_search_text || '%'
            OR c.description ILIKE '%' || p_search_text || '%'
            OR c.department::VARCHAR ILIKE '%' || p_search_text || '%'
            OR c.location ILIKE '%' || p_search_text || '%'
            OR c.internal_note ILIKE '%' || p_search_text || '%'
        )
        AND (
            p_salary_min IS NULL
            OR c.salary_max IS NULL
            OR c.salary_max >= p_salary_min
        )
        AND (
            p_salary_max IS NULL
            OR c.salary_min IS NULL
            OR c.salary_min <= p_salary_max
        )
        AND (p_date_add_from IS NULL OR c.date_add >= p_date_add_from)
        AND (p_date_add_to IS NULL OR c.date_add <= p_date_add_to)
        AND (p_date_publish_from IS NULL OR c.date_publish >= p_date_publish_from)
        AND (p_date_publish_to IS NULL OR c.date_publish <= p_date_publish_to)
        AND (p_date_close_from IS NULL OR c.date_close >= p_date_close_from)
        AND (p_date_close_to IS NULL OR c.date_close <= p_date_close_to)
        AND (p_add_by IS NULL OR c.add_by = ANY(p_add_by))

    ORDER BY
        c.date_add DESC,
        c.id DESC

    LIMIT GREATEST(COALESCE(p_per_page, 1000), 1)

    OFFSET
        GREATEST(COALESCE(p_page, 1) - 1, 0)
        * GREATEST(COALESCE(p_per_page, 1000), 1);
$$;


-- Upsert
CREATE OR REPLACE FUNCTION upsert_careers(
    p_careers JSONB
)
RETURNS SETOF careers
LANGUAGE plpgsql
AS $$
BEGIN
    -- RAISE EXCEPTION 'p_careers %', p_careers;
    RETURN QUERY
    WITH src AS (
        SELECT
            COALESCE(NULLIF(p->>'id', '')::UUID,gen_random_uuid()) AS id,
            p->>'title' AS title,
            COALESCE(p->>'status','DRAFT') AS status,
            NULLIF(p->>'department', '') AS department,
            NULLIF(p->>'location', '') AS location,
            COALESCE(p->>'type','FULLTIME') AS type,
            p->>'description' AS description,
            NULLIF(p->>'requirement', '') AS requirement,
            COALESCE(NULLIF(p->>'vacancies', '')::INTEGER,1) AS vacancies,
            NULLIF(p->>'salary_min','')::NUMERIC(12, 2) AS salary_min,
            NULLIF(p->>'salary_max','')::NUMERIC(12, 2) AS salary_max,
            COALESCE(p->>'salary_type','') AS salary_type,
            COALESCE(p->>'currency','') AS currency,
            COALESCE(NULLIF(p->>'is_undisclosed', '')::BOOLEAN,FALSE) AS is_undisclosed,
            p->>'internal_note' AS internal_note,
            COALESCE(NULLIF(p->>'date_add', '')::TIMESTAMPTZ,NOW()) AS date_add,
            NULLIF(p->>'date_publish','')::TIMESTAMPTZ AS date_publish,
            NOW() AS date_edit,
            NULLIF(p->>'date_close','')::TIMESTAMPTZ AS date_close,
            NULLIF(p->>'add_by','')::UUID AS add_by,
            NULLIF(p->>'publish_by','')::UUID AS publish_by,
            NULLIF(p->>'edit_by','')::UUID AS edit_by,
            NULLIF(p->>'close_by','')::UUID AS close_by,
            p->'metadata' AS metadata

        FROM jsonb_array_elements(p_careers) p
    ),

    upserted AS (
        INSERT INTO careers (
            id,
            title,
            status,
            department,
            location,
            type,
            description,
            requirement,
            vacancies,
            salary_min,
            salary_max,
            salary_type,
            currency,
            is_undisclosed,
            internal_note,
            date_add,
            date_publish,
            date_edit,
            date_close,
            add_by,
            publish_by,
            edit_by,
            close_by,
            metadata
        )
        SELECT *
        FROM src

        ON CONFLICT (id)
        DO UPDATE SET
            title = EXCLUDED.title,
            status = EXCLUDED.status,
            department = EXCLUDED.department,
            location = EXCLUDED.location,
            type = EXCLUDED.type,
            description = EXCLUDED.description,
            requirement = EXCLUDED.requirement,
            vacancies = EXCLUDED.vacancies,
            salary_min = EXCLUDED.salary_min,
            salary_max = EXCLUDED.salary_max,
            salary_type = EXCLUDED.salary_type,
            currency = EXCLUDED.currency,
            is_undisclosed = EXCLUDED.is_undisclosed,
            internal_note = EXCLUDED.internal_note,
            date_publish = EXCLUDED.date_publish,
            date_edit = NOW(),
            date_close = EXCLUDED.date_close,
            publish_by = EXCLUDED.publish_by,
            edit_by = EXCLUDED.edit_by,
            close_by = EXCLUDED.close_by,
            metadata = EXCLUDED.metadata

        RETURNING *
    )

    SELECT *
    FROM upserted;

END;
$$;