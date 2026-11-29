-- Dev seed data, loaded into a fresh stack on every run. Changes here ride with a feature (workspace may change only env/ and seed/).
CREATE TABLE IF NOT EXISTS carts (id text PRIMARY KEY);
CREATE TABLE IF NOT EXISTS cart_items (
  cart_id     text    NOT NULL REFERENCES carts(id),
  sku         text    NOT NULL,
  name        text    NOT NULL,
  qty         integer NOT NULL CHECK (qty > 0),
  price_cents integer NOT NULL CHECK (price_cents >= 0),
  PRIMARY KEY (cart_id, sku)
);
INSERT INTO carts (id) VALUES ('seed-cart-1') ON CONFLICT DO NOTHING;
INSERT INTO cart_items (cart_id, sku, name, qty, price_cents) VALUES
  ('seed-cart-1', 'MUG-01', 'Coffee mug', 2, 2500),
  ('seed-cart-1', 'TEE-01', 'T-shirt',    1, 5000)
ON CONFLICT DO NOTHING;
