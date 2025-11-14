-- Create Bingo onboarding table (idempotent) and seed data matching API sample

CREATE TABLE IF NOT EXISTS bingo_menu_master (
  id VARCHAR(64) PRIMARY KEY,
  label TEXT NOT NULL,
  display_order INT NOT NULL UNIQUE
);

-- Seed bingo menu items in the exact order required by API (1..25)
INSERT INTO bingo_menu_master(id, label, display_order) VALUES
  ('pineapple_pizza', '파인애플 피자', 1),
  ('cilantro', '고수', 2),
  ('blue_cheese', '블루치즈', 3),
  ('durian', '두리안', 4),
  ('natto', '낫토', 5),
  ('mala_spicy_numbing', '마라(화자/저림)', 6),
  ('offal_gopchang', '내장·곱창', 7),
  ('anchovy', '앤초비', 8),
  ('olive', '올리브', 9),
  ('kimchi_strong', '김치·강발효', 10),
  ('sashimi', '생선회(사시미)', 11),
  ('yukhoe', '육회', 12),
  ('pyeongyang_naengmyeon', '평양냉면', 13),
  ('tteokbokki', '떡볶이', 14),
  ('salad', '샐러드', 15),
  ('lamb_mutton', '양고기(머튼)', 16),
  ('truffle_oil', '트러플 오일', 17),
  ('cheonggukjang', '청국장', 18),
  ('uni', '성게알(우니)', 19),
  ('mint_chocolate', '민트초코', 20),
  ('jajangmyeon', '자장면', 21),
  ('jokbal', '족발', 22),
  ('yangnyeom_chicken', '양념치킨(달콤매콤)', 23),
  ('sundae', '순대', 24),
  ('smoke_barbecue', '스모크/바비큐', 25)
ON CONFLICT DO NOTHING;


