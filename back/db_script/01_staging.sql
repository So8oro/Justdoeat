-- 매번 적재 전에 실행(생성 + 초기화)
CREATE TABLE IF NOT EXISTS staging_restaurant_raw (
  name                              TEXT,
  road_address                      TEXT,
  lot_address                       TEXT,
  lat                               TEXT,
  lon                               TEXT,
  phone                             TEXT,
  category_raw                      TEXT,
  category1                         TEXT,
  category2                         TEXT,
  category3                         TEXT,
  "KakaoID"                         TEXT,
  link                              TEXT,
  source                            TEXT,
  created_at                        TEXT,
  updated_at_x                      TEXT,
  enrich_kakao_rating               TEXT,
  enrich_kakao_review_count         TEXT,
  enrich_blog_review_count          TEXT,
  enrich_photos_top3                TEXT,  -- JSON array of URL
  enrich_menu_json                  TEXT,  -- JSON array of {name,price,...}
  enrich_ai_summary_json            TEXT,  -- JSON object
  enrich_opening_hours_json         TEXT,  -- JSON array
  enrich_wait_or_congestion_json    TEXT,  -- JSON object/array
  enrich_parking                    TEXT,  -- TRUE/FALSE
  enrich_reservation                TEXT,  -- TRUE/FALSE
  enrich_tags                       TEXT,  -- JSON array of {title,keywords[]}
  enrich_last_crawled_at            TEXT,
  updated_at_y                      TEXT
);

TRUNCATE TABLE staging_restaurant_raw;
