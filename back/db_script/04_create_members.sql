-- 04_create_members.sql
-- 엔티티 @Table 이름이 'members'라고 가정합니다.
-- (만약 네 엔티티가 @Table(name="users")이면, 아래에서 members -> users 로 바꿔서 실행해도 됩니다)

CREATE TABLE IF NOT EXISTS members (
                                       id         BIGSERIAL PRIMARY KEY,
                                       user_id    VARCHAR(64)  NOT NULL UNIQUE,
    password   TEXT         NOT NULL,
    image_url  TEXT,
    role       VARCHAR(20)  NOT NULL,   -- Enum은 문자열 보관
    age_group  VARCHAR(20)  NOT NULL,
    gender     VARCHAR(20)  NOT NULL,

    region_id  BIGINT NULL REFERENCES region(region_id),

    created_at TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ  NOT NULL DEFAULT now()
    );

-- updated_at 자동 갱신 트리거
CREATE OR REPLACE FUNCTION set_members_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_members_updated_at ON members;
CREATE TRIGGER trg_members_updated_at
    BEFORE UPDATE ON members
    FOR EACH ROW EXECUTE FUNCTION set_members_updated_at();

-- 조회/조인 성능용 인덱스
CREATE INDEX IF NOT EXISTS idx_members_region_id ON members(region_id);
