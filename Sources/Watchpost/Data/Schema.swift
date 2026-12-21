import Foundation

let databaseSchema = """
    CREATE TABLE IF NOT EXISTS feeds (
        id            INTEGER PRIMARY KEY,
        url           TEXT UNIQUE NOT NULL,
        title         TEXT NOT NULL,
        site_url      TEXT NOT NULL DEFAULT '',
        etag          TEXT NOT NULL DEFAULT '',
        last_modified TEXT NOT NULL DEFAULT ''
    );
    CREATE TABLE IF NOT EXISTS articles (
        id            INTEGER PRIMARY KEY,
        feed_id       INTEGER NOT NULL REFERENCES feeds(id) ON DELETE CASCADE,
        link          TEXT NOT NULL,
        title         TEXT NOT NULL,
        author        TEXT NOT NULL DEFAULT '',
        author_email  TEXT NOT NULL DEFAULT '',
        pub_date      TEXT NOT NULL DEFAULT '',
        summary       TEXT NOT NULL DEFAULT '',
        content       TEXT NOT NULL DEFAULT '',
        fetched_at    TEXT NOT NULL,
        read          INTEGER NOT NULL DEFAULT 0,
        full          INTEGER NOT NULL DEFAULT 0,
        UNIQUE(feed_id, link)
    );
    CREATE INDEX IF NOT EXISTS idx_articles_feed ON articles(feed_id);
    CREATE INDEX IF NOT EXISTS idx_articles_pubdate ON articles(pub_date);
    CREATE TABLE IF NOT EXISTS settings (
        id          INTEGER PRIMARY KEY CHECK (id = 1),
        article_cap INTEGER NOT NULL DEFAULT 0
    );
    INSERT OR IGNORE INTO settings (id, article_cap) VALUES (1, 0);

    CREATE VIRTUAL TABLE IF NOT EXISTS articles_fts USING fts5(
        title, summary, content,
        content='articles', content_rowid='id'
    );
    CREATE TRIGGER IF NOT EXISTS articles_ai AFTER INSERT ON articles BEGIN
        INSERT INTO articles_fts(rowid, title, summary, content) VALUES (new.id, new.title, new.summary, new.content);
    END;
    CREATE TRIGGER IF NOT EXISTS articles_ad AFTER DELETE ON articles BEGIN
        INSERT INTO articles_fts(articles_fts, rowid, title, summary, content) VALUES('delete', old.id, old.title, old.summary, old.content);
    END;
    CREATE TRIGGER IF NOT EXISTS articles_au AFTER UPDATE ON articles BEGIN
        INSERT INTO articles_fts(articles_fts, rowid, title, summary, content) VALUES('delete', old.id, old.title, old.summary, old.content);
        INSERT INTO articles_fts(rowid, title, summary, content) VALUES (new.id, new.title, new.summary, new.content);
    END;
    """
