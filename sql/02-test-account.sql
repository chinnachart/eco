-- Local GM test account: username "test", password "test", GM level 255
-- (255 meets the level of every command in Config/GMCommand.csv).
-- Stored in plain text: with scripts/patch_sagaeco.py applied, the server accepts
-- clients that send either the password or its MD5 (tested both ways with
-- tools/smoketest). Don't reuse a real password here.
INSERT INTO `login` (`username`,`password`,`deletepass`,`gmlevel`)
VALUES ('test', 'test', 'test', 255);
