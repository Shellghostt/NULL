-- Public synthetic probe only. No account, password, or vault tables in M0.
CREATE TABLE foundation_health (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    value TEXT NOT NULL
);
INSERT INTO foundation_health (id, value) VALUES (1, 'NULL foundation');
