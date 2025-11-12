-- ✅ 03_region.sql (정리 버전)
-- region 테이블 + members에 region_id FK 추가만 포함
-- Author: Jang / Updated: 2025-11-12

-- 0) PostGIS 확장
CREATE EXTENSION IF NOT EXISTS postgis;

------------------------------------------------------------
-- 1) region 마스터 테이블
------------------------------------------------------------
CREATE TABLE IF NOT EXISTS region (
                                      region_id   BIGSERIAL PRIMARY KEY,
                                      name        VARCHAR(50)  NOT NULL,
    address     VARCHAR(255) NOT NULL,
    geom        geometry(Point, 4326) NOT NULL,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
    );

-- 공간 인덱스
CREATE INDEX IF NOT EXISTS idx_region_geom ON region USING GIST (geom);

-- updated_at 자동 갱신 트리거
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

------------------------------------------------------------
-- 2) members 테이블에 지역 FK만 연결 (중복 방지)
------------------------------------------------------------
ALTER TABLE members
    ADD COLUMN IF NOT EXISTS region_id BIGINT NULL REFERENCES region(region_id);

CREATE INDEX IF NOT EXISTS idx_members_region_id ON members(region_id);

------------------------------------------------------------
-- 3) 샘플 상권 데이터 (중복 방지)
------------------------------------------------------------
INSERT INTO region (name, address, geom)
VALUES
    ('역삼역',  '서울 강남구 테헤란로 145', ST_SetSRID(ST_MakePoint(127.0369, 37.5006), 4326)),
    ('강남역',  '서울 강남구 강남대로 396', ST_SetSRID(ST_MakePoint(127.0276, 37.4979), 4326)),
    ('선릉역', '서울 강남구 테헤란로 426', ST_SetSRID(ST_MakePoint(127.0454, 37.5045), 4326))
    ON CONFLICT DO NOTHING;
