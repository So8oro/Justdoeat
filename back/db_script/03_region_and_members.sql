-- 03_region_and_members.sql

-- 1) region 마스터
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

-- 공간 인덱스
CREATE INDEX IF NOT EXISTS idx_region_geom ON region USING GIST (geom);

-- 2) members 테이블 확장 (필드명/테이블명은 실제 DB에 맞춰서)
ALTER TABLE members
    ADD COLUMN IF NOT EXISTS region_id BIGINT NULL REFERENCES region(region_id);

ALTER TABLE members
    ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT now();

ALTER TABLE members
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();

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

-- 3) 샘플 상권 2~3개 (중복 방지)
INSERT INTO region (name, address, geom)
VALUES
    ('역삼역', '서울 강남구 테헤란로 145', ST_SetSRID(ST_MakePoint(127.0369, 37.5006), 4326))
    ON CONFLICT DO NOTHING;
