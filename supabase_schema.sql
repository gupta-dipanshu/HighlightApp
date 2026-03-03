-- Highlights table for Supabase
CREATE TABLE IF NOT EXISTS highlights (
    id UUID PRIMARY KEY,
    content TEXT NOT NULL,
    title TEXT,
    author TEXT,
    source_type TEXT NOT NULL DEFAULT 'Manual',
    source_url TEXT,
    location TEXT,
    note TEXT,
    tags TEXT[] DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    highlighted_at TIMESTAMPTZ,
    last_reviewed_at TIMESTAMPTZ,
    next_review_at TIMESTAMPTZ,
    ease_factor DOUBLE PRECISION NOT NULL DEFAULT 2.5,
    interval INTEGER NOT NULL DEFAULT 0,
    repetitions INTEGER NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ  -- Soft delete for sync
);

-- Index for sync queries
CREATE INDEX idx_highlights_updated_at ON highlights(updated_at);

-- Auto-update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_highlights_updated_at
    BEFORE UPDATE ON highlights
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();

-- Disable RLS since this is single-user
ALTER TABLE highlights DISABLE ROW LEVEL SECURITY;
