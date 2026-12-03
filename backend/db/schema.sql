-- Aegis PostgreSQL Schema
-- Compatible with PostgreSQL 13+ (uses built-in gen_random_uuid())

CREATE OR REPLACE FUNCTION haversine_km(
    lat1 DOUBLE PRECISION,
    lon1 DOUBLE PRECISION,
    lat2 DOUBLE PRECISION,
    lon2 DOUBLE PRECISION
) RETURNS DOUBLE PRECISION AS $$
DECLARE
    r CONSTANT DOUBLE PRECISION := 6371.0;
    dlat DOUBLE PRECISION;
    dlon DOUBLE PRECISION;
    a DOUBLE PRECISION;
BEGIN
    IF lat1 IS NULL OR lon1 IS NULL OR lat2 IS NULL OR lon2 IS NULL THEN
        RETURN NULL;
    END IF;

    dlat := RADIANS(lat2 - lat1);
    dlon := RADIANS(lon2 - lon1);
    a := SIN(dlat / 2.0) * SIN(dlat / 2.0)
       + COS(RADIANS(lat1)) * COS(RADIANS(lat2))
       * SIN(dlon / 2.0) * SIN(dlon / 2.0);
    RETURN 2.0 * r * ASIN(SQRT(LEAST(1.0, GREATEST(0.0, a))));
END;
$$ LANGUAGE plpgsql IMMUTABLE;

CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email VARCHAR(255) NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    full_name VARCHAR(150) NOT NULL,
    phone VARCHAR(30),
    role VARCHAR(30) NOT NULL DEFAULT 'community_member'
        CHECK (role IN ('community_member', 'volunteer', 'ngo_coordinator')),
    is_email_verified BOOLEAN NOT NULL DEFAULT FALSE,
    is_available_to_help BOOLEAN NOT NULL DEFAULT TRUE,
    latitude DOUBLE PRECISION,
    longitude DOUBLE PRECISION,
    last_location_at TIMESTAMPTZ,
    fcm_token TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_users_location
    ON users (latitude, longitude)
    WHERE latitude IS NOT NULL AND longitude IS NOT NULL;

CREATE TABLE IF NOT EXISTS help_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    requester_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    title VARCHAR(200) NOT NULL,
    description TEXT,
    category VARCHAR(50) NOT NULL DEFAULT 'health'
        CHECK (category IN ('health', 'food_water', 'shelter', 'rescue', 'supplies', 'other')),
    urgency VARCHAR(20) NOT NULL DEFAULT 'high'
        CHECK (urgency IN ('critical', 'high', 'medium')),
    status VARCHAR(30) NOT NULL DEFAULT 'open'
        CHECK (status IN ('open', 'in_progress', 'resolved', 'cancelled')),
    latitude DOUBLE PRECISION NOT NULL,
    longitude DOUBLE PRECISION NOT NULL,
    location_label VARCHAR(255),
    radius_km DOUBLE PRECISION NOT NULL DEFAULT 5.0,
    media_type VARCHAR(20) NOT NULL DEFAULT 'none'
        CHECK (media_type IN ('none', 'audio', 'video')),
    media_url TEXT,
    media_mime_type VARCHAR(100),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_help_requests_status_created
    ON help_requests (status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_help_requests_location
    ON help_requests (latitude, longitude);

CREATE TABLE IF NOT EXISTS help_responses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    request_id UUID NOT NULL REFERENCES help_requests(id) ON DELETE CASCADE,
    helper_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status VARCHAR(30) NOT NULL DEFAULT 'coming'
        CHECK (status IN ('coming', 'arrived', 'completed', 'cancelled')),
    eta_minutes INTEGER,
    helper_latitude DOUBLE PRECISION,
    helper_longitude DOUBLE PRECISION,
    note TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (request_id, helper_id)
);

CREATE INDEX IF NOT EXISTS idx_help_responses_request
    ON help_responses (request_id, status);

CREATE TABLE IF NOT EXISTS chat_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    request_id UUID NOT NULL REFERENCES help_requests(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    message_text TEXT NOT NULL,
    message_type VARCHAR(20) NOT NULL DEFAULT 'text'
        CHECK (message_type IN ('text', 'system', 'location_ping', 'rag_suggestion')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_chat_messages_request_created
    ON chat_messages (request_id, created_at ASC);

CREATE TABLE IF NOT EXISTS notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    request_id UUID REFERENCES help_requests(id) ON DELETE CASCADE,
    type VARCHAR(40) NOT NULL
        CHECK (type IN ('nearby_help_request', 'helper_joined', 'new_chat_message', 'request_resolved')),
    title VARCHAR(200) NOT NULL,
    body TEXT NOT NULL,
    distance_km DOUBLE PRECISION,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_created
    ON notifications (user_id, is_read, created_at DESC);

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS is_email_verified BOOLEAN NOT NULL DEFAULT FALSE;

CREATE TABLE IF NOT EXISTS email_otps (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email VARCHAR(255) NOT NULL,
    otp_code VARCHAR(10) NOT NULL,
    expires_at TIMESTAMPTZ NOT NULL,
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_email_otps_email_created
    ON email_otps (email, created_at DESC);

ALTER TABLE chat_messages
    DROP CONSTRAINT IF EXISTS chat_messages_message_type_check;

ALTER TABLE chat_messages
    ADD CONSTRAINT chat_messages_message_type_check
    CHECK (message_type IN ('text', 'system', 'location_ping', 'rag_suggestion'));

CREATE TABLE IF NOT EXISTS rag_knowledge_docs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    slug VARCHAR(100) NOT NULL UNIQUE,
    category VARCHAR(50) NOT NULL,
    title VARCHAR(200) NOT NULL,
    content TEXT NOT NULL,
    keywords TEXT[] NOT NULL DEFAULT '{}',
    source_citation VARCHAR(200) NOT NULL DEFAULT 'Aegis Humanitarian First-Aid Guide',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS help_completions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    request_id UUID NOT NULL UNIQUE REFERENCES help_requests(id) ON DELETE CASCADE,
    requester_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    primary_helper_id UUID REFERENCES users(id) ON DELETE SET NULL,
    helper_ids UUID[] NOT NULL DEFAULT '{}',
    helpers_count INTEGER NOT NULL DEFAULT 0,
    outcome VARCHAR(40) NOT NULL DEFAULT 'helped'
        CHECK (outcome IN ('helped', 'completed', 'referred_to_clinic', 'partial_aid')),
    resolution_notes TEXT,
    response_time_minutes INTEGER,
    completed_by UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    completed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_help_completions_completed_at
    ON help_completions (completed_at DESC);
