-- PostGIS가 없다면 먼저(한 번만):
-- CREATE EXTENSION IF NOT EXISTS postgis;

-- ===== ENUMs =====
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'price_range_enum') THEN
    CREATE TYPE price_range_enum AS ENUM ('LOW','MEDIUM','HIGH','PREMIUM');
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'tag_type_enum') THEN
    CREATE TYPE tag_type_enum AS ENUM (
      'FLAVOR','INGREDIENT','METHOD','TEXTURE','TEMPERATURE','BASE',
      'AMBIENCE','SITUATION','PRICE_AMENITY','PURPOSE','COMPANION','TBC'
    );
  END IF;
END$$;

-- ===== MAIN TABLES =====
CREATE TABLE IF NOT EXISTS restaurant (
  restaurant_id    BIGSERIAL PRIMARY KEY,
  kakao_id         BIGINT UNIQUE,
  name             VARCHAR(200),
  address          VARCHAR(255),
  address_lot      VARCHAR(255),
  geom             geometry(Point,4326),
  phone            VARCHAR(30),
  kakao_summary    JSONB,
  category1        VARCHAR(100),
  category2        VARCHAR(100),
  category3        VARCHAR(100),
  kakao_url        TEXT,
  kakao_rating     DECIMAL(2,1),
  kakao_review_cnt INT,
  blog_review_cnt  INT,
  price_range      price_range_enum,
  image            JSONB,
  menu             JSONB,
  kakao_visits     JSONB,
  is_parking       BOOLEAN,
  is_reservation   BOOLEAN,
  created_at       TIMESTAMPTZ,
  updated_at       TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS tag (
  tag_id      BIGSERIAL PRIMARY KEY,
  name        VARCHAR(100),
  type        tag_type_enum,
  created_at  TIMESTAMPTZ,
  updated_at  TIMESTAMPTZ,
  UNIQUE (type, name)     -- 같은 타입/이름 조합은 1회만
);

CREATE TABLE IF NOT EXISTS restaurant_tag (
  restaurant_id  BIGINT NOT NULL REFERENCES restaurant(restaurant_id) ON DELETE CASCADE,
  tag_id         BIGINT NOT NULL REFERENCES tag(tag_id) ON DELETE CASCADE,
  weight         DECIMAL(3,2),
  confidence     DECIMAL(3,2),
  created_at     TIMESTAMPTZ,
  updated_at     TIMESTAMPTZ,
  PRIMARY KEY (restaurant_id, tag_id)
);

CREATE TABLE IF NOT EXISTS restaurant_hour (
  restaurant_hour_id BIGSERIAL PRIMARY KEY,
  restaurant_id      BIGINT NOT NULL REFERENCES restaurant(restaurant_id) ON DELETE CASCADE,
  dow                SMALLINT,               -- 1~7=월~일, 0=공휴일
  "open"             TIME,
  "close"            TIME,
  break_open         TIME,
  break_close        TIME,
  is_holiday         BOOLEAN,
  created_at         TIMESTAMPTZ,
  updated_at         TIMESTAMPTZ
);

-- ===== Index (검색 속도용) =====
CREATE INDEX IF NOT EXISTS idx_restaurant_geom ON restaurant USING GIST (geom);
CREATE INDEX IF NOT EXISTS idx_restaurant_kakao_id ON restaurant (kakao_id);
CREATE INDEX IF NOT EXISTS idx_restaurant_category ON restaurant (category1, category2, category3);
