\echo '==== [02_merge.sql] START ================================================='
SET client_min_messages TO NOTICE;
\timing on

WITH
-- 1) 원본 → 가공 소스
src AS (
  SELECT
    NULLIF("KakaoID",'')::BIGINT AS kakao_id,
    NULLIF(name,'')              AS name,
    NULLIF(road_address,'')      AS address,
    NULLIF(lot_address,'')       AS address_lot,
    NULLIF(phone,'')             AS phone,
    NULLIF(link,'')              AS kakao_url,
    NULLIF(category1,'')         AS category1,
    NULLIF(category2,'')         AS category2,
    NULLIF(category3,'')         AS category3,
    CASE
      WHEN NULLIF(lon,'') IS NOT NULL AND NULLIF(lat,'') IS NOT NULL
      THEN ST_SetSRID(ST_MakePoint((lon)::double precision, (lat)::double precision),4326)
      ELSE NULL
    END AS geom,
    NULLIF(enrich_ai_summary_json,'')::jsonb            AS kakao_summary,
    NULLIF(enrich_photos_top3,'')::jsonb                AS image,
    NULLIF(enrich_menu_json,'')::jsonb                  AS menu,
    NULLIF(enrich_wait_or_congestion_json,'')::jsonb    AS kakao_visits,
    NULLIF(enrich_opening_hours_json,'')::jsonb         AS opening_hours,
    NULLIF(enrich_tags,'')::jsonb                       AS tags_json,
    NULLIF(enrich_kakao_rating,'')::numeric             AS kakao_rating,
    NULLIF(enrich_kakao_review_count,'')::int           AS kakao_review_cnt,
    NULLIF(enrich_blog_review_count,'')::int            AS blog_review_cnt,
    CASE lower(coalesce(enrich_parking,''))     WHEN 'true' THEN TRUE WHEN 'false' THEN FALSE ELSE NULL END AS is_parking,
    CASE lower(coalesce(enrich_reservation,'')) WHEN 'true' THEN TRUE WHEN 'false' THEN FALSE ELSE NULL END AS is_reservation,
    COALESCE(NULLIF(updated_at_y,''), NULLIF(updated_at_x,''), NULLIF(created_at,''))::timestamptz AS updated_at,
    NULLIF(created_at,'')::timestamptz                  AS created_at
  FROM staging_restaurant_raw
),

-- 2) 메뉴 가격대 산출
price_calc AS (
  SELECT
    s.kakao_id,
    CASE
      WHEN COUNT(p.price) = 0 THEN NULL
      WHEN COUNT(p.price) >= 3
        THEN ((SUM(p.price)::numeric - MIN(p.price) - MAX(p.price)) / NULLIF(COUNT(p.price)-2,0))
      ELSE AVG(p.price)::numeric
    END AS avg_wo_minmax
  FROM src s
  LEFT JOIN LATERAL (
    SELECT (x->>'price')::numeric AS price
    FROM jsonb_array_elements(COALESCE(s.menu,'[]'::jsonb)) AS x
    WHERE (x->>'price') ~ '^[0-9]+(\.[0-9]+)?$'
  ) p ON TRUE
  GROUP BY s.kakao_id
),
price_band AS (
  SELECT
    kakao_id,
    CASE
      WHEN avg_wo_minmax IS NULL THEN NULL
      WHEN avg_wo_minmax <= 10000 THEN 'LOW'::price_range_enum
      WHEN avg_wo_minmax <= 25000 THEN 'MEDIUM'::price_range_enum
      WHEN avg_wo_minmax <= 60000 THEN 'HIGH'::price_range_enum
      ELSE 'PREMIUM'::price_range_enum
    END AS price_range
  FROM price_calc
),

-- 3) restaurant UPSERT
upsert_restaurant AS (
  INSERT INTO restaurant AS r (
    kakao_id, name, address, address_lot, geom, phone,
    kakao_summary, category1, category2, category3,
    kakao_url, kakao_rating, kakao_review_cnt, blog_review_cnt,
    price_range, image, menu, kakao_visits, is_parking, is_reservation,
    created_at, updated_at
  )
  SELECT
    s.kakao_id, s.name, s.address, s.address_lot, s.geom, s.phone,
    s.kakao_summary, s.category1, s.category2, s.category3,
    s.kakao_url, s.kakao_rating, s.kakao_review_cnt, s.blog_review_cnt,
    pb.price_range, s.image, s.menu, s.kakao_visits, s.is_parking, s.is_reservation,
    s.created_at, COALESCE(s.updated_at, now())
  FROM src s
  LEFT JOIN price_band pb USING (kakao_id)
  ON CONFLICT (kakao_id) DO UPDATE SET
    name             = EXCLUDED.name,
    address          = EXCLUDED.address,
    address_lot      = EXCLUDED.address_lot,
    geom             = EXCLUDED.geom,
    phone            = EXCLUDED.phone,
    kakao_summary    = EXCLUDED.kakao_summary,
    category1        = EXCLUDED.category1,
    category2        = EXCLUDED.category2,
    category3        = EXCLUDED.category3,
    kakao_url        = EXCLUDED.kakao_url,
    kakao_rating     = EXCLUDED.kakao_rating,
    kakao_review_cnt = EXCLUDED.kakao_review_cnt,
    blog_review_cnt  = EXCLUDED.blog_review_cnt,
    price_range      = EXCLUDED.price_range,
    image            = EXCLUDED.image,
    menu             = EXCLUDED.menu,
    kakao_visits     = EXCLUDED.kakao_visits,
    is_parking       = EXCLUDED.is_parking,
    is_reservation   = EXCLUDED.is_reservation,
    updated_at       = now()
  RETURNING r.restaurant_id, r.kakao_id
),

/* ===== 영업시간 ===== */
del_hours AS (
  DELETE FROM restaurant_hour rh
  USING upsert_restaurant ur
  WHERE rh.restaurant_id = ur.restaurant_id
  RETURNING rh.restaurant_id
),
hours_src AS (
  SELECT ur.restaurant_id, s.opening_hours
  FROM upsert_restaurant ur
  JOIN src s USING (kakao_id)
  WHERE s.opening_hours IS NOT NULL
),
hours_src_count AS (
  SELECT COUNT(*) AS source_hours_rows FROM hours_src
),
ins_hours AS (
  INSERT INTO restaurant_hour (
    restaurant_id, dow, "open", "close",
    break_open, break_close, is_holiday,
    created_at, updated_at
  )
  WITH normalized AS (
    SELECT
      h.restaurant_id,
      elem->>'period'                            AS period_raw,
      trim(elem->>'day')                         AS day_trim,
      -- open/close 문자열 (open_close 또는 openClose)
      COALESCE(elem->>'open_close', elem->>'openClose') AS oc,
      -- breaks 배열(문자열 배열일 수도, 객체 배열일 수도 있어 대비)
      CASE
        WHEN jsonb_typeof(elem->'breaks') = 'array' THEN elem->'breaks'
        ELSE '[]'::jsonb
      END AS breaks_json
    FROM hours_src h
    , LATERAL jsonb_array_elements(h.opening_hours) elem
  ),
  parsed_hours AS (
    SELECT
      n.*,
      -- 영업시간 "HH:MM ~ HH:MM" / "HH:MM-HH:MM" 등 허용
      (regexp_matches(n.oc,
        '^\s*([0-2]?\d:[0-5]\d)\s*[\-~–—]\s*([0-2]?\d:[0-5]\d)\s*$'
      )) AS m
    FROM normalized n
    WHERE n.oc IS NOT NULL
  ),
  -- 휴게시간: breaks 배열에서 첫 번째 "HH:MM ~ HH:MM" 패턴을 파싱
  parsed_break AS (
    SELECT
      p.*,
      (
        SELECT regexp_matches(btxt,
               '([0-2]?\d:[0-5]\d)\s*[\-~–—]\s*([0-2]?\d:[0-5]\d)')
        FROM (
          SELECT
            CASE
              WHEN jsonb_typeof(b) = 'string' THEN b::text::jsonb
              ELSE b
            END AS bj
          FROM jsonb_array_elements(p.breaks_json) b
        ) q
        CROSS JOIN LATERAL (
          -- 문자열화 (양끝 따옴표 제거)
          SELECT trim(bj::text, '"') AS btxt
        ) s
        WHERE s.btxt ~ '([0-2]?\d:[0-5]\d)\s*[\-~–—]\s*([0-2]?\d:[0-5]\d)'
        LIMIT 1
      ) AS bm
    FROM parsed_hours p
  )
  SELECT
    restaurant_id,

    -- 요일 매핑(공백/잡문자 방어)
    CASE
      WHEN (day_trim IS NULL OR day_trim = '')
           AND (regexp_replace(coalesce(period_raw,''), '\s+', '', 'g') = '공휴일')
        THEN 0
      WHEN regexp_replace(coalesce(day_trim,''), '\s+', '', 'g') = '월' THEN 1
      WHEN regexp_replace(coalesce(day_trim,''), '\s+', '', 'g') = '화' THEN 2
      WHEN regexp_replace(coalesce(day_trim,''), '\s+', '', 'g') = '수' THEN 3
      WHEN regexp_replace(coalesce(day_trim,''), '\s+', '', 'g') = '목' THEN 4
      WHEN regexp_replace(coalesce(day_trim,''), '\s+', '', 'g') = '금' THEN 5
      WHEN regexp_replace(coalesce(day_trim,''), '\s+', '', 'g') = '토' THEN 6
      WHEN regexp_replace(coalesce(day_trim,''), '\s+', '', 'g') = '일' THEN 7
      ELSE NULL
    END AS dow,

    -- ✅ open / close (24:00 → 23:59:59)
    CASE WHEN m[1] IS NOT NULL THEN (m[1])::time END AS "open",
    CASE
      WHEN m[2] = '24:00' THEN time '23:59:59'
      WHEN m[2] IS NOT NULL THEN (m[2])::time
    END AS "close",

    -- ✅ break_open / break_close
    CASE
      WHEN bm IS NOT NULL THEN (bm)[1]::time
      ELSE NULL::time
    END AS break_open,
    CASE
      WHEN bm IS NOT NULL AND (bm)[2] = '24:00' THEN time '23:59:59'
      WHEN bm IS NOT NULL THEN (bm)[2]::time
      ELSE NULL::time
    END AS break_close,

    -- ✅ 공휴일 플래그
    (regexp_replace(coalesce(period_raw,''), '\s+', '', 'g') = '공휴일') AS is_holiday,

    now(), now()
  FROM parsed_break
  RETURNING 1
),

/* ===== 태그 ===== */

del_rtag AS (
  DELETE FROM restaurant_tag rt
  USING upsert_restaurant ur
  WHERE rt.restaurant_id = ur.restaurant_id
  RETURNING rt.restaurant_id
),

tags_src AS (
  SELECT ur.restaurant_id, s.tags_json
  FROM upsert_restaurant ur
  JOIN src s USING (kakao_id)
  WHERE s.tags_json IS NOT NULL
),
tags_src_count AS (
  SELECT COUNT(*) AS source_tag_rows FROM tags_src
),
tag_rows AS (
  SELECT
    ts.restaurant_id,
    (
      CASE
        WHEN obj->>'title' = '분위기'      THEN 'AMBIENCE'
        WHEN obj->>'title' = '방문 목적'    THEN 'PURPOSE'
        WHEN obj->>'title' = '맛'          THEN 'FLAVOR'
        WHEN obj->>'title' = '동반인'      THEN 'COMPANION'
        WHEN obj->>'title' = '가격/편의'    THEN 'PRICE_AMENITY'
        WHEN coalesce(obj->>'title','') = '' THEN
          CASE
            WHEN kw IN ('단체석','주차','예약','노키즈존') THEN 'PRICE_AMENITY'
            ELSE 'TBC'
          END
        ELSE 'TBC'
      END
    )::tag_type_enum AS type,
    trim(kw) AS name
  FROM tags_src ts,
       LATERAL jsonb_array_elements(ts.tags_json) AS obj,
       LATERAL jsonb_array_elements_text(coalesce(obj->'keywords','[]'::jsonb)) AS kw
  WHERE trim(kw) <> ''
),
ins_tag AS (
  INSERT INTO tag (type, name, created_at, updated_at)
  SELECT DISTINCT tr.type, tr.name, now(), now()
  FROM tag_rows tr
  ON CONFLICT (type, name) DO NOTHING
  RETURNING tag_id
),
-- 🔁 restaurant LEFT JOIN 으로 완화 (confidence는 매칭 실패 시 0)
link_tag AS (
  INSERT INTO restaurant_tag (restaurant_id, tag_id, weight, confidence, created_at, updated_at)
  SELECT
    tr.restaurant_id,
    t.tag_id,
    2.00 AS weight,
    LEAST(1.0, COALESCE(r.blog_review_cnt, 0) / 100.0)::decimal(3,2) AS confidence,
    now(), now()
  FROM tag_rows tr
  JOIN tag t
    ON t.type = tr.type AND t.name = tr.name
  LEFT JOIN restaurant r
    ON r.restaurant_id = tr.restaurant_id
  ON CONFLICT (restaurant_id, tag_id) DO UPDATE
    SET weight     = EXCLUDED.weight,
        confidence = EXCLUDED.confidence,
        updated_at = now()
  RETURNING 1
)

-- 6) 요약 로그
SELECT
  (SELECT COUNT(*) FROM upsert_restaurant) AS upserted_restaurants,
  (SELECT source_hours_rows FROM hours_src_count) AS source_hours_rows,
  (SELECT COUNT(*) FROM del_hours)               AS deleted_hours_before,
  (SELECT COUNT(*) FROM ins_hours)               AS inserted_hours,
  (SELECT source_tag_rows FROM tags_src_count)   AS source_tag_rows,
  (SELECT COUNT(*) FROM del_rtag)                AS deleted_tag_links_before,
  (SELECT COUNT(*) FROM ins_tag)                 AS inserted_new_tags,
  (SELECT COUNT(*) FROM link_tag)                AS linked_tags;

\echo '==== [02_merge.sql] DONE =================================================='
