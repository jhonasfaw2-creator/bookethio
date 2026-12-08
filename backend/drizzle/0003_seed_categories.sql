-- The app's categories. Admins can add more later.
INSERT INTO "categories" ("id", "name", "name_am", "icon_name", "sort_order") VALUES
  ('barber', 'Barber', 'የወንድ ፀጉር', 'barber', 1),
  ('beauty', 'Beauty', 'ውበት', 'beauty', 2),
  ('fitness', 'Fitness', 'አካል ብቃት', 'fitness', 3),
  ('medical', 'Medical', 'ሕክምና', 'medical', 4),
  ('auto', 'Auto', 'ተሽከርካሪ', 'auto', 5),
  ('photography', 'Photography', 'ፎቶግራፍ', 'photography', 6),
  ('cleaning', 'Cleaning', 'ጽዳት', 'cleaning', 7),
  ('moving', 'Moving', 'ማሸጋገር', 'moving', 8)
ON CONFLICT ("id") DO NOTHING;
