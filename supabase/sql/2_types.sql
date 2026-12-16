
-- Career response type 
DROP TYPE IF EXISTS careers_response_type CASCADE;
CREATE TYPE careers_response_type AS (
    id UUID,
    title VARCHAR(255),
    status VARCHAR(50),
    department VARCHAR(50),
    location VARCHAR(255),
    type VARCHAR(50),
    description TEXT,
    requirement TEXT,
    vacancies INTEGER,
    salary_min NUMERIC(12, 2),
    salary_max NUMERIC(12, 2),
    salary_type VARCHAR(50),
    currency VARCHAR(3),
    is_undisclosed BOOLEAN,
    internal_note TEXT,
    date_add TIMESTAMPTZ,
    date_publish TIMESTAMPTZ,
    date_edit TIMESTAMPTZ,
    date_close TIMESTAMPTZ,
    add_by UUID,
    publish_by UUID,
    edit_by UUID,
    close_by UUID,
    metadata JSONB
);

DROP TYPE IF EXISTS files_v5_response_type CASCADE;
CREATE TYPE files_v5_response_type AS (
    id UUID,
    account_id UUID,
    name VARCHAR(255),
    original_name VARCHAR(255),
    mime_type VARCHAR(255),
    storage_disk VARCHAR(50),
    storage_bucket VARCHAR(255),
    storage_path TEXT,
    storage_region VARCHAR(255),
    storage_endpoint TEXT,
    visibility VARCHAR(50),
    file_extension VARCHAR(50),
    file_size BIGINT,
    width INTEGER,
    height INTEGER,
    duration_seconds NUMERIC(12,3),
    status VARCHAR(50),
    date_add TIMESTAMPTZ,
    date_edit TIMESTAMPTZ,
    date_trash TIMESTAMPTZ,
    add_by UUID,
    edit_by UUID,
    delete_by UUID,
    metadata JSONB
);

DROP TYPE IF EXISTS file_attachments_response_type CASCADE;

CREATE TYPE file_attachments_response_type AS (
    id UUID,
    file_id UUID,
    name VARCHAR(255),
    entity_type VARCHAR(255),
    entity_id VARCHAR(255),
    collection_name VARCHAR(50),
    is_primary BOOLEAN,
    sort_order INTEGER,
    date_add TIMESTAMPTZ
);

-- Product response type 
DROP TYPE IF EXISTS products_response_type CASCADE;
CREATE TYPE products_response_type AS (
    id UUID,
    account_id UUID,
    account_alias_id TEXT,
    status VARCHAR(255), -- DRAFT, ACTIVE, ARCHIVED
    name TEXT,
    slug TEXT,
    description TEXT,
    images JSONB,
    price NUMERIC,
    currency VARCHAR(3),
    stock INTEGER,
    tags VARCHAR(255)[],
    categories VARCHAR(255)[],
    subjects VARCHAR(255)[],
    address TEXT,
    areas VARCHAR(255)[],
    area VARCHAR(255),
    place TEXT,
    attributes JSONB,
    note TEXT, 
    position INTEGER,
    group_id UUID,
    variant_id UUID,
    variant_attribute JSONB,
    is_default_variant BOOLEAN,
    date_add TIMESTAMPTZ,
    date_edit TIMESTAMPTZ,
    add_by UUID,
    edit_by UUID,
    metadata JSONB,

    -- Joins
    group_name TEXT,
    variant_name TEXT,
    product_variants JSONB,
    files JSONB  -- Attachment
);

-- Product response type 
DROP TYPE IF EXISTS product_groups_response_type CASCADE;
CREATE TYPE product_groups_response_type AS (
    id UUID,
    account_id UUID,
    name TEXT,
    position INTEGER,
    status VARCHAR(255), -- ACTIVE, ARCHIVED
    date_add TIMESTAMPTZ,
    date_edit TIMESTAMPTZ,
    add_by UUID,
    edit_by UUID,
    metadata JSONB
)


DROP TYPE IF EXISTS promotions_response_type CASCADE;
CREATE TYPE promotions_response_type AS (
  id UUID,
  account_id UUID,
  status promotion_status,
  name TEXT,
  description TEXT,
  enabled BOOLEAN,
  priority INT,
  stackable BOOLEAN,
  exclusive BOOLEAN,
  metadata JSONB,
  schedule JSONB,
  limits JSONB,
  conditions JSONB,
  actions JSONB
);