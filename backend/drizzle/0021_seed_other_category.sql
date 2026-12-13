-- Any business that works by appointment can join: "Other" takes its own name (custom_category).
INSERT INTO "categories" ("id", "name", "name_am", "icon_name", "sort_order") VALUES
  ('other', 'Other', 'ሌላ', 'other', 99)
ON CONFLICT ("id") DO NOTHING;
