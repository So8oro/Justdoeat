-- ✅ 04_create_members.sql (최신 구조 반영)
-- Member 엔티티에 맞춘 DB 스키마

CREATE TABLE IF NOT EXISTS region (
                                      region_id   BIGSERIAL PRIMARY KEY,
                                      name        VARCHAR(50)  NOT NULL,
    address     VARCHAR(255) NOT NULL,
    geom        geometry(Point, 4326) NOT NULL,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
    );

-- updated_at 자동 갱신
CREATE OR REPLACE FUNCTION set_region_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_region_updated_at ON region;
CREATE TRIGGER trg_region_updated_at
    BEFORE UPDATE ON region
    FOR EACH ROW EXECUTE FUNCTION set_region_updated_at();

CREATE INDEX IF NOT EXISTS idx_region_geom ON region USING GIST (geom);

------------------------------------------------------------
-- ✅ Members 테이블 (코드와 완전히 일치)
------------------------------------------------------------
CREATE TABLE IF NOT EXISTS members (
                                       user_id    BIGSERIAL PRIMARY KEY,              -- PK
                                       name       VARCHAR(100)  NOT NULL UNIQUE,      -- 로그인용 문자열
    password   TEXT          NOT NULL,
    image_url  TEXT,
    role       VARCHAR(20)   NOT NULL,
    age_group  VARCHAR(20)   NOT NULL,
    gender     VARCHAR(20)   NOT NULL,
    region_id  BIGINT NULL REFERENCES region(region_id),

    created_at TIMESTAMPTZ   NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ   NOT NULL DEFAULT now()
    );

-- ✅ updated_at 자동 갱신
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

-- ✅ 조회/조인 성능용 인덱스
CREATE INDEX IF NOT EXISTS idx_members_region_id ON members(region_id);
