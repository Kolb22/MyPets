CREATE TABLE pets (
    id uuid PRIMARY KEY,
    owner_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 80),
    feeding_instructions text CHECK (char_length(feeding_instructions) BETWEEN 1 AND 1000),
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX pets_owner_created_idx ON pets (owner_id, created_at DESC, id DESC);

CREATE TABLE pet_share_links (
    token text PRIMARY KEY,
    pet_id uuid NOT NULL REFERENCES pets(id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT CURRENT_TIMESTAMP,
    revoked_at timestamptz
);

CREATE UNIQUE INDEX pet_share_links_one_active_idx
    ON pet_share_links (pet_id) WHERE revoked_at IS NULL;
