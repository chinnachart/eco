-- Local test account: username "test", password "test", GM level 255.
-- Stored as lowercase MD5 hex of the password (common ECO client convention;
-- if your client sends the plain password instead, store 'test' here).
INSERT INTO `login` (`username`,`password`,`deletepass`,`gmlevel`)
VALUES ('test', MD5('test'), MD5('test'), 255);
