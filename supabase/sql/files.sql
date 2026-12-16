DROP FUNCTION IF EXISTS get_files_v5;
DROP FUNCTION IF EXISTS upsert_files_v5 CASCADE; 
DROP FUNCTION IF EXISTS get_files;
DROP FUNCTION IF EXISTS upsert_files CASCADE; 
SELECT pg_stat_clear_snapshot();

CREATE OR REPLACE FUNCTION get_files_v5(
    p_account_id UUID[] DEFAULT NULL,
    p_id UUID[] DEFAULT NULL,
    p_status VARCHAR[] DEFAULT NULL,
    p_mime_type VARCHAR[] DEFAULT NULL,
    p_storage_disk VARCHAR[] DEFAULT NULL,
    p_storage_bucket VARCHAR[] DEFAULT NULL,
    p_storage_region VARCHAR[] DEFAULT NULL,
    p_visibility VARCHAR[] DEFAULT NULL,
    p_file_size NUMERIC DEFAULT NULL,
    p_date_add_from TIMESTAMPTZ DEFAULT NULL,
    p_date_add_to TIMESTAMPTZ DEFAULT NULL,
    p_date_trash_from TIMESTAMPTZ DEFAULT NULL,
    p_date_trash_to TIMESTAMPTZ DEFAULT NULL,
    p_add_by UUID[] DEFAULT NULL,
    p_search_text TEXT DEFAULT NULL,

    -- For offset pagination
    p_per_page INT DEFAULT 20,
    p_page INT DEFAULT 1,
    p_order_by TEXT DEFAULT 'date_add.DESC'
)
RETURNS SETOF files_v5_response_type
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_sort_column TEXT;
    v_sort_direction TEXT;
    v_limit INT;
    v_offset BIGINT;
BEGIN

    -- Pagination
    v_limit := LEAST(GREATEST(COALESCE(p_per_page, 10), 1), 1000);

    v_offset := (
        GREATEST(COALESCE(p_page, 1), 1)::BIGINT - 1
    ) * v_limit;

    -- Parse sorting
    v_sort_column := LOWER(SPLIT_PART(COALESCE(p_order_by, 'date_add.DESC'), '.', 1));
    v_sort_direction := UPPER(SPLIT_PART(COALESCE(p_order_by, 'date_add.DESC'), '.', 2));

    -- Allowlisted sorting columns
    IF v_sort_column NOT IN (
        'date_add',
        'date_edit',
        'date_trash',
        'name',
        'file_size',
        'status'
    ) THEN
        v_sort_column := 'date_add';
    END IF;

    IF v_sort_direction NOT IN ('ASC', 'DESC') THEN
        v_sort_direction := 'DESC';
    END IF;

    RETURN QUERY

    SELECT
        f.id,
        f.account_id,
        f.name,
        f.original_name,
        f.mime_type,
        f.storage_disk,
        f.storage_bucket,
        f.storage_path,
        f.storage_region,
        f.storage_endpoint,
        f.visibility,
        f.file_extension,
        f.file_size,
        f.width,
        f.height,
        f.duration_seconds,
        f.status,
        f.date_add,
        f.date_edit,
        f.date_trash,
        f.add_by,
        f.edit_by,
        f.delete_by,
        f.metadata
    FROM files_v5 f

    WHERE
        TRUE
        -- Account
        AND (
            p_account_id IS NULL
            OR f.account_id = ANY(p_account_id)
        )

        -- ID filter
        AND (
            p_id IS NULL
            OR f.id = ANY(p_id)
        )

        -- Status
        AND (
            p_status IS NULL
            OR f.status = ANY(p_status)
        )

        -- MIME type
        AND (
            p_mime_type IS NULL
            OR f.mime_type = ANY(p_mime_type)
        )

        -- Storage disk
        AND (
            p_storage_disk IS NULL
            OR f.storage_disk = ANY(p_storage_disk)
        )

        -- Storage bucket
        AND (
            p_storage_bucket IS NULL
            OR f.storage_bucket = ANY(p_storage_bucket)
        )

        -- Storage region
        AND (
            p_storage_region IS NULL
            OR f.storage_region = ANY(p_storage_region)
        )

        -- Visibility
        AND (
            p_visibility IS NULL
            OR f.visibility = ANY(p_visibility)
        )

        -- File size (exact match)
        AND (
            p_file_size IS NULL
            OR f.file_size = p_file_size
        )

        -- Date added range
        AND (
            p_date_add_from IS NULL
            OR f.date_add >= p_date_add_from
        )

        AND (
            p_date_add_to IS NULL
            OR f.date_add <= p_date_add_to
        )

        -- Date trashed range
        AND (
            p_date_trash_from IS NULL
            OR f.date_trash >= p_date_trash_from
        )

        AND (
            p_date_trash_to IS NULL
            OR f.date_trash <= p_date_trash_to
        )

        -- Added by
        AND (
            p_add_by IS NULL
            OR f.add_by = ANY(p_add_by)
        )

        -- Search
        AND (
            p_search_text IS NULL
            OR TRIM(p_search_text) = ''
            OR f.name ILIKE '%' || TRIM(p_search_text) || '%'
            OR f.original_name ILIKE '%' || TRIM(p_search_text) || '%'
            OR f.mime_type ILIKE '%' || TRIM(p_search_text) || '%'
        )

    ORDER BY
        CASE WHEN v_sort_column = 'date_add' AND v_sort_direction = 'ASC' THEN f.date_add END ASC,
        CASE WHEN v_sort_column = 'date_add' AND v_sort_direction = 'DESC' THEN f.date_add END DESC,

        CASE WHEN v_sort_column = 'date_edit' AND v_sort_direction = 'ASC' THEN f.date_edit END ASC,
        CASE WHEN v_sort_column = 'date_edit' AND v_sort_direction = 'DESC' THEN f.date_edit END DESC,

        CASE WHEN v_sort_column = 'date_trash' AND v_sort_direction = 'ASC' THEN f.date_trash END ASC,
        CASE WHEN v_sort_column = 'date_trash' AND v_sort_direction = 'DESC' THEN f.date_trash END DESC,

        CASE WHEN v_sort_column = 'name' AND v_sort_direction = 'ASC' THEN f.name END ASC,
        CASE WHEN v_sort_column = 'name' AND v_sort_direction = 'DESC' THEN f.name END DESC,

        CASE WHEN v_sort_column = 'file_size' AND v_sort_direction = 'ASC' THEN f.file_size END ASC,
        CASE WHEN v_sort_column = 'file_size' AND v_sort_direction = 'DESC' THEN f.file_size END DESC,

        CASE WHEN v_sort_column = 'status' AND v_sort_direction = 'ASC' THEN f.status END ASC,
        CASE WHEN v_sort_column = 'status' AND v_sort_direction = 'DESC' THEN f.status END DESC,

        f.id DESC

    LIMIT v_limit
    OFFSET v_offset;

END;
$$;


CREATE OR REPLACE FUNCTION upsert_files_v5(
    p_files JSONB
)
RETURNS SETOF files_v5_response_type
LANGUAGE plpgsql
AS $$
BEGIN

    IF p_files IS NULL OR jsonb_typeof(p_files) <> 'array' THEN
        RAISE EXCEPTION 'p_files must be a JSONB array';
    END IF;

    RETURN QUERY
    INSERT INTO files_v5 AS f (
        id,
        account_id,
        name,
        original_name,
        mime_type,
        storage_disk,
        storage_bucket,
        storage_path,
        storage_region,
        storage_endpoint,
        visibility,
        file_extension,
        file_size,
        width,
        height,
        duration_seconds,
        status,
        date_add,
        date_edit,
        date_trash,
        add_by,
        edit_by,
        delete_by,
        metadata
    )
    SELECT
        COALESCE(NULLIF(x.data->>'id', '')::UUID, gen_random_uuid()),
        (x.data->>'account_id')::UUID,
        x.data->>'name',
        x.data->>'original_name',
        x.data->>'mime_type',
        x.data->>'storage_disk',
        x.data->>'storage_bucket',
        x.data->>'storage_path',
        x.data->>'storage_region',
        x.data->>'storage_endpoint',
        x.data->>'visibility',
        x.data->>'file_extension',
        (x.data->>'file_size')::BIGINT,
        (x.data->>'width')::INTEGER,
        (x.data->>'height')::INTEGER,
        (x.data->>'duration_seconds')::NUMERIC(12,3),
        x.data->>'status',
        COALESCE(NULLIF(x->>'date_add', '')::TIMESTAMPTZ,NOW()) AS date_add,
        (x.data->>'date_edit')::TIMESTAMPTZ,
        (x.data->>'date_trash')::TIMESTAMPTZ,
        (x.data->>'add_by')::UUID,
        (x.data->>'edit_by')::UUID,
        (x.data->>'delete_by')::UUID,
        x.data->'metadata'

    FROM jsonb_array_elements(p_files) AS x(data)

    ON CONFLICT (id)
    DO UPDATE SET
        account_id = COALESCE(EXCLUDED.account_id, f.account_id),
        name = COALESCE(EXCLUDED.name, f.name),
        original_name = COALESCE(EXCLUDED.original_name, f.original_name),
        mime_type = COALESCE(EXCLUDED.mime_type, f.mime_type),
        storage_disk = COALESCE(EXCLUDED.storage_disk, f.storage_disk),
        storage_bucket = COALESCE(EXCLUDED.storage_bucket, f.storage_bucket),
        storage_path = COALESCE(EXCLUDED.storage_path, f.storage_path),
        storage_region = COALESCE(EXCLUDED.storage_region, f.storage_region),
        storage_endpoint = COALESCE(EXCLUDED.storage_endpoint, f.storage_endpoint),
        visibility = COALESCE(EXCLUDED.visibility, f.visibility),
        file_extension = COALESCE(EXCLUDED.file_extension, f.file_extension),
        file_size = COALESCE(EXCLUDED.file_size, f.file_size),
        width = COALESCE(EXCLUDED.width, f.width),
        height = COALESCE(EXCLUDED.height, f.height),
        duration_seconds = COALESCE(EXCLUDED.duration_seconds, f.duration_seconds),
        status = COALESCE(EXCLUDED.status, f.status),
        date_trash = EXCLUDED.date_trash,
        delete_by = EXCLUDED.delete_by,
        metadata = COALESCE(EXCLUDED.metadata, f.metadata),
        date_edit = NOW(),
        edit_by = COALESCE(EXCLUDED.edit_by, f.edit_by)

    RETURNING
        f.id,
        f.account_id,
        f.name,
        f.original_name,
        f.mime_type,
        f.storage_disk,
        f.storage_bucket,
        f.storage_path,
        f.storage_region,
        f.storage_endpoint,
        f.visibility,
        f.file_extension,
        f.file_size,
        f.width,
        f.height,
        f.duration_seconds,
        f.status,
        f.date_add,
        f.date_edit,
        f.date_trash,
        f.add_by,
        f.edit_by,
        f.delete_by,
        f.metadata;

END;
$$;