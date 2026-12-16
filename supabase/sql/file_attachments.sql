
DROP FUNCTION IF EXISTS get_file_attachments;
DROP FUNCTION IF EXISTS upsert_file_attachments CASCADE; 
DROP FUNCTION IF EXISTS delete_file_attachments CASCADE;

SELECT pg_stat_clear_snapshot();

CREATE OR REPLACE FUNCTION get_file_attachments(
    p_id UUID[] DEFAULT NULL,
    p_file_id UUID[] DEFAULT NULL,
    p_entity_id VARCHAR[] DEFAULT NULL,
    p_entity_type VARCHAR[] DEFAULT NULL,
    p_collection_name VARCHAR[] DEFAULT NULL,
    p_date_add_from TIMESTAMPTZ DEFAULT NULL,
    p_date_add_to TIMESTAMPTZ DEFAULT NULL,
    p_add_by UUID[] DEFAULT NULL,
    p_search_text TEXT DEFAULT NULL,
    p_per_page INT DEFAULT 20,
    p_page INT DEFAULT 1,
    p_order_by TEXT DEFAULT 'sort_order.ASC'
)
RETURNS SETOF file_attachments_response_type
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_column TEXT;
    v_order_direction TEXT;
BEGIN

    -- Validate pagination
    p_per_page := GREATEST(COALESCE(p_per_page, 20), 1);
    p_page := GREATEST(COALESCE(p_page, 1), 1);

    -- Parse sorting
    v_order_column := LOWER(
        SPLIT_PART(COALESCE(p_order_by, 'sort_order.ASC'), '.', 1)
    );

    v_order_direction := UPPER(
        SPLIT_PART(COALESCE(p_order_by, 'sort_order.ASC'), '.', 2)
    );

    -- Whitelist sortable columns
    IF v_order_column NOT IN (
        'id',
        'file_id',
        'name',
        'entity_type',
        'entity_id',
        'collection_name',
        'is_primary',
        'sort_order',
        'date_add'
    ) THEN
        v_order_column := 'sort_order';
    END IF;

    IF v_order_direction NOT IN ('ASC', 'DESC') THEN
        v_order_direction := 'ASC';
    END IF;

    RETURN QUERY EXECUTE FORMAT(
        $QUERY$
        SELECT
            fa.id,
            fa.file_id,
            fa.name,
            fa.entity_type,
            fa.entity_id,
            fa.collection_name,
            fa.is_primary,
            fa.sort_order,
            fa.date_add

        FROM file_attachments fa

        WHERE
            ($1 IS NULL OR fa.id = ANY($1))
            AND ($2 IS NULL OR fa.file_id = ANY($2))
            AND ($3 IS NULL OR fa.entity_id = ANY($3))
            AND ($4 IS NULL OR fa.entity_type = ANY($4))
            AND ($5 IS NULL OR fa.collection_name = ANY($5))

            AND ($6 IS NULL OR fa.date_add >= $6)
            AND ($7 IS NULL OR fa.date_add <= $7)

            AND (
                $8 IS NULL
                OR fa.name ILIKE '%%' || $8 || '%%'
                OR fa.entity_id ILIKE '%%' || $8 || '%%'
                OR fa.entity_type ILIKE '%%' || $8 || '%%'
                OR fa.collection_name ILIKE '%%' || $8 || '%%'
            )

        ORDER BY fa.%I %s, fa.id ASC

        LIMIT $9
        OFFSET $10
        $QUERY$,
        v_order_column,
        v_order_direction
    )
    USING
        p_id,
        p_file_id,
        p_entity_id,
        p_entity_type,
        p_collection_name,
        p_date_add_from,
        p_date_add_to,
        p_search_text,
        p_per_page,
        (p_page - 1) * p_per_page;

END;
$$;

CREATE OR REPLACE FUNCTION upsert_file_attachments(
    p_attachments JSONB
)
RETURNS SETOF file_attachments_response_type
LANGUAGE plpgsql
AS $$
DECLARE
    v_item JSONB;
    v_id UUID;
BEGIN

    IF p_attachments IS NULL
       OR jsonb_typeof(p_attachments) <> 'array' THEN
        RAISE EXCEPTION 'p_attachments must be a JSONB array';
    END IF;

    FOR v_item IN
        SELECT value
        FROM jsonb_array_elements(p_attachments)
    LOOP

        v_id := NULLIF(v_item->>'id', '')::UUID;

        IF v_id IS NOT NULL THEN

            -- UPDATE existing record
            RETURN QUERY
            UPDATE file_attachments fa
            SET
                file_id = COALESCE(
                    NULLIF(v_item->>'file_id', '')::UUID,
                    fa.file_id
                ),
                name = COALESCE(v_item->>'name', fa.name),
                entity_type = COALESCE(v_item->>'entity_type', fa.entity_type),
                entity_id = COALESCE(v_item->>'entity_id', fa.entity_id),
                collection_name = COALESCE(v_item->>'collection_name', fa.collection_name),
                is_primary = COALESCE(
                    (v_item->>'is_primary')::BOOLEAN,
                    fa.is_primary
                ),
                sort_order = COALESCE(
                    (v_item->>'sort_order')::INTEGER,
                    fa.sort_order
                )
            WHERE fa.id = v_id
            RETURNING
                fa.id,
                fa.file_id,
                fa.name,
                fa.entity_type,
                fa.entity_id,
                fa.collection_name,
                fa.is_primary,
                fa.sort_order,
                fa.date_add;

        ELSE

            -- INSERT new record
            IF NULLIF(v_item->>'file_id', '') IS NULL THEN
                RAISE EXCEPTION 'file_id is required when inserting a new attachment';
            END IF;

            RETURN QUERY
            INSERT INTO file_attachments (
                file_id,
                name,
                entity_type,
                entity_id,
                collection_name,
                is_primary,
                sort_order,
                date_add
            )
            VALUES (
                (v_item->>'file_id')::UUID,
                v_item->>'name',
                v_item->>'entity_type',
                v_item->>'entity_id',
                v_item->>'collection_name',
                COALESCE((v_item->>'is_primary')::BOOLEAN, FALSE),
                COALESCE((v_item->>'sort_order')::INTEGER, 0),
                COALESCE((v_item->>'date_add')::TIMESTAMPTZ, NOW())
            )
            RETURNING
                id,
                file_id,
                name,
                entity_type,
                entity_id,
                collection_name,
                is_primary,
                sort_order,
                date_add;

        END IF;

    END LOOP;

END;
$$;


-- Detach a file from entity by perma delete the file attachment
CREATE OR REPLACE FUNCTION delete_file_attachments(
    p_id UUID[]
)
RETURNS SETOF file_attachments_response_type
LANGUAGE plpgsql
AS $$
BEGIN

    IF p_id IS NULL OR ARRAY_LENGTH(p_id, 1) IS NULL THEN
        RETURN;
    END IF;

    RETURN QUERY
    DELETE FROM file_attachments fa
    WHERE fa.id = ANY(p_id)
    RETURNING
        fa.id,
        fa.file_id,
        fa.name,
        fa.entity_type,
        fa.entity_id,
        fa.collection_name,
        fa.is_primary,
        fa.sort_order,
        fa.date_add;

END;
$$;