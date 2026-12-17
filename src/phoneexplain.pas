unit PhoneExplain;

{$mode ObjFPC}{$H+}

// The page that explains unlocking with the phone to the person who sets it
// up. What it says has to stay true to PhoneLink, VaultCrypt and the app.

interface

// For TInkPage.LoadHTML. It has a light and a dark set of colors and no
// background of its own, so it follows the page's Color.
function PhoneExplainer: string;

implementation

// Everything is drawn with boxes, as LazInk has no vector pictures. Sizes are
// in em, so the drawings grow with the font.
const
  Style =
    ':root { --text: #1f2530; --soft: #566072; --line: #cfd7e2; --card: #ffffff; --page: #f5f7fa;' +
    ' --pc: #2463ad; --pcback: #e6effa; --phone: #17735a; --phoneback: #e0f3ec;' +
    ' --key: #9a6200; --keyback: #fdf3dc; --good: #1d7a3d; --bad: #b3332c; --badback: #fcebe9; --on: #ffffff }' +
    '@media (prefers-color-scheme: dark) { :root { --text: #e6e9ee; --soft: #b0b8c4; --line: #4c5664; --card: #2b313a; --page: #252a32;' +
    ' --pc: #8ebcf5; --pcback: #20344d; --phone: #7dd6b4; --phoneback: #1c3d33;' +
    ' --key: #efc05a; --keyback: #40351c; --good: #7fd698; --bad: #f59a92; --badback: #47282a; --on: #14181e } }' +
    'body { margin: 4px 14px 20px 14px; color: var(--text); line-height: 1.4 }' + 'h1 { font-size: 1.6em; margin: 10px 0 8px 0 }' +
    'h2 { font-size: 1.25em; margin: 30px 0 6px 0 }' + 'p { margin: 0 0 10px 0 }' + '.soft { color: var(--soft) }' +
    '.pc { color: var(--pc) } .phone { color: var(--phone) } .key { color: var(--key) } .good { color: var(--good) } .bad { color: var(--bad) }' +
    // the two lanes, each with its line down the middle
    '.flow { position: relative; margin: 12px 0; padding-bottom: 12px }' + '.lane { position: absolute; top: 0; bottom: 0; width: 44%; border-radius: 12px }' +
    '.lane.l { left: 0; background: var(--pcback) } .lane.r { right: 0; background: var(--phoneback) }' +
    '.life { position: absolute; top: 5em; bottom: 24px; width: 2px }' + '.life.l { left: 22%; background: var(--pc) } .life.r { right: 22%; background: var(--phone) }' +
    '.row { position: relative; display: grid; grid-template-columns: 44% 12% 44%; align-items: center; margin-top: 12px }' +
    '.head { text-align: center; font-weight: bold; padding-top: 10px }' +
    '.card { background: var(--card); border: 1px solid var(--line); border-radius: 8px; padding: 7px 9px; margin: 0 8px; font-size: 0.92em }' +
    '.card b { font-size: 1.04em }' + '.wide { position: relative; margin: 12px 8px 0 8px; background: var(--keyback); border: 2px solid var(--key) }' +
    '.equal { text-align: center; font-weight: bold; font-size: 1.5em; color: var(--key) }' +
    // the number both show
    '.digits { text-align: center; font-size: 1.5em; font-weight: bold; padding: 1px 0; color: var(--key) }' + '.mid { text-align: center }' +
    // what goes from one lane to the other
    '.msg { position: relative; margin: 12px 22% 0 22%; display: flex; justify-content: center }' +
    '.msg .bar { position: absolute; left: 0; right: 0; top: 50%; height: 2px; margin-top: -1px; background: var(--soft) }' +
    '.msg .ah { position: absolute; top: 50%; margin-top: -6px } .msg .e { right: 0 } .msg .w { left: 0 }' +
    '.msg .tag { position: relative; max-width: 78%; background: var(--page); border: 1px solid var(--soft); border-radius: 10px; padding: 3px 9px; text-align: center; font-size: 0.86em }'
    +
    // arrowheads: two triangles each
    '.ah { width: 9px; height: 12px } .ah div { height: 6px }' + '.ah.e .a { background: linear-gradient(to top right, var(--soft) 47%, transparent 53%) }' +
    '.ah.e .b { background: linear-gradient(to bottom right, var(--soft) 47%, transparent 53%) }' +
    '.ah.w .a { background: linear-gradient(to top left, var(--soft) 47%, transparent 53%) }' +
    '.ah.w .b { background: linear-gradient(to bottom left, var(--soft) 47%, transparent 53%) }' +
    '.ah.s { width: 14px; height: 9px; display: flex; margin: 0 auto } .ah.s div { width: 7px; height: 9px }' +
    '.ah.s .a { background: linear-gradient(to bottom left, var(--soft) 47%, transparent 53%) }' +
    '.ah.s .b { background: linear-gradient(to bottom right, var(--soft) 47%, transparent 53%) }' +
    '.stem { width: 2px; height: 12px; margin: 0 auto; background: var(--soft) }' +
    // the picture of the safes
    '.pair { display: grid; grid-template-columns: 1fr 1fr; gap: 12px } .pair .card { margin: 0 } .card.opens { margin: 3px 0 0 0 } .after { margin-top: 10px }' +
    '.vault { background: var(--keyback); border: 2px solid var(--key); border-radius: 12px; padding: 8px 10px 10px 10px }' +
    '.join { margin: 0 calc(25% - 4px); height: 12px; border: 2px solid var(--soft); border-top: 0 }' +
    // small drawings
    '.screen { width: 2.6em; height: 1.7em; border: 2px solid var(--pc); border-radius: 4px; margin: 0 auto }' +
    '.foot { width: 1.3em; height: 3px; margin: 3px auto 5px auto; background: var(--pc) }' +
    '.handy { width: 1.25em; height: 2.1em; border: 2px solid var(--phone); border-radius: 5px; margin: 0 auto 4px auto; position: relative }' +
    '.handy div { position: absolute; left: 0.3em; right: 0.3em; bottom: 3px; height: 2px; background: var(--phone) }' +
    '.safe { width: 2.6em; height: 2.2em; border: 2px solid var(--key); border-radius: 5px; margin: 0 auto 5px auto; position: relative }' +
    '.safe div { position: absolute; left: 50%; top: 50%; width: 1.2em; height: 1.2em; margin: -0.6em 0 0 -0.6em; box-sizing: border-box; border: 2px solid var(--key); border-radius: 0.6em }'
    +
    // questions and lists
    '.ask { background: var(--page); border: 1px solid var(--line); border-radius: 8px; padding: 9px 12px; margin: 0 0 10px 0 }' +
    '.ask h3 { font-size: 1.05em; margin: 0 0 3px 0 } .ask p { margin: 0 }' + '.ask.warn { background: var(--badback); border: 1px solid var(--bad) }' +
    '.note { background: var(--keyback); border-left: 4px solid var(--key); padding: 9px 12px; margin: 12px 0 }' + '.note p { margin: 0 }' +
    'ul { margin: 4px 0 0 0; padding-left: 1.1em } li { margin: 0 0 4px 0 }' + '.chips { display: flex; align-items: center; margin: 6px 0 8px 0 }' +
    '.chip { flex: 1 1 0; background: var(--card); border: 1px solid var(--line); border-radius: 8px; padding: 5px 6px; text-align: center; font-size: 0.9em }' +
    '.chips .ah { flex: 0 0 9px; margin: 0 5px }' +
    'table { width: 100%; border-collapse: collapse; font-size: 0.9em } td { padding: 5px 8px 5px 0; border-bottom: 1px solid var(--line); vertical-align: top } tr:last-child td { border-bottom: 0 } td.name { white-space: nowrap; font-weight: bold; padding-right: 12px }';

  Computer = '<div class="screen"></div><div class="foot"></div>';
  Phone = '<div class="handy"><div></div></div>';
  Safe = '<div class="safe"><div></div></div>';
  ToRight = '<div class="ah e"><div class="a"></div><div class="b"></div></div>';
  ToLeft = '<div class="ah w"><div class="a"></div><div class="b"></div></div>';
  Down = '<div class="stem"></div><div class="ah s"><div class="a"></div><div class="b"></div></div>';

function Card(const Title, Text: string): string;
begin
  Result := '<div class="card"><b>' + Title + '</b><br>' + Text + '</div>';
end;

function Row(const Left, Middle, Right: string): string;
begin
  Result := '<div class="row"><div>' + Left + '</div><div>' + Middle + '</div><div>' + Right + '</div></div>';
end;

function OnComputer(const Title, Text: string): string;
begin
  Result := Row(Card(Title, Text), '', '');
end;

function OnPhone(const Title, Text: string): string;
begin
  Result := Row('', '', Card(Title, Text));
end;

function OnBoth(const Both, Middle: string): string;
begin
  Result := Row(Both, Middle, Both);
end;

// The same number on both screens.
function BothShow(const Number: string): string;
begin
  Result := OnBoth('<div class="card mid">Shows the number<div class="digits">' + Number + '</div></div>', '<div class="equal">=</div>');
end;

function Message(const Text: string; FromComputer, FromPhone: boolean): string;
begin
  Result := '<div class="msg"><div class="bar"></div>';
  if FromPhone then
    Result := Result + ToLeft;
  if FromComputer then
    Result := Result + ToRight;
  Result := Result + '<div class="tag">' + Text + '</div></div>';
end;

function ByYou(const Title, Text: string): string;
begin
  Result := '<div class="card wide"><b>' + Title + '</b><br>' + Text + '</div>';
end;

function Flow(const Steps: string): string;
begin
  Result := '<div class="flow"><div class="lane l"></div><div class="lane r"></div><div class="life l"></div><div class="life r"></div>' +
    Row('<div class="head pc">' + Computer + 'Computer</div>', '', '<div class="head phone">' + Phone + 'Phone</div>') + Steps + '</div>';
end;

function Question(const Title, Text: string): string;
begin
  Result := '<div class="ask"><h3>' + Title + '</h3>' + Text + '</div>';
end;

function Idea: string;

  procedure Add(const Part: string);
  begin
    Result := Result + Part;
  end;

begin
  Result := '';
  Add('<h1>Unlocking with the phone</h1>');
  Add('<p>Your vault is locked with one long random key. The vault file also holds two small safes with a copy of that key in each: ' +
    'your master password opens one, your phone opens the other. <b>Either one alone is enough.</b></p>');
  Add('<div class="pair">');
  Add('<div class="card mid"><div>' + Computer + '</div><b>Master password</b><br>you type it</div>');
  Add('<div class="card mid"><div>' + Phone + '</div><b>Phone</b><br>you touch its sensor</div>');
  Add('</div>');
  Add('<div class="pair"><div>' + Down + '</div><div>' + Down + '</div></div>');
  Add('<div class="vault"><div class="pair">');
  Add('<div class="card mid">' + Safe + '<b>Small safe 1</b><br>a copy of the key</div>');
  Add('<div class="card mid">' + Safe + '<b>Small safe 2</b><br>a copy of the key</div>');
  Add('</div><div class="join"></div>' + Down);
  Add('<div class="card mid opens"><b class="key">The vault opens</b><br>It is the same key, whichever safe it came from.</div></div>');
  Add('<p class="after">The phone does not replace the master password. It is a second way in, and the first one stays.</p>');
end;

function SettingUp: string;
var
  Steps: string;

  procedure Add(const Step: string);
  begin
    Steps := Steps + Step;
  end;

begin
  Steps := '';
  Add(ByYou('Pair the two over Bluetooth', 'Use the Bluetooth settings of the system, the same way you would add a headset.'));
  Add(OnPhone('Wait for the computer', 'In the Agneta app, tap <b>Connect a computer with Agneta</b>.'));
  Add(OnComputer('Start', 'In the menu of Agneta, choose <b>Phone</b> and click <b>Connect a phone</b>.'));
  Add(OnBoth(Card('Makes a key', 'One half stays secret here.'), ''));
  Add(Message('the other halves<br>of the two keys', True, True));
  Add(BothShow('417 905'));
  Add(ByYou('You compare the two numbers', '<b class="good">All six digits are the same:</b> say yes on both.<br>' +
    '<b class="bad">They differ:</b> say no on both, and start again.'));
  Add(Message('what opens small safe&nbsp;2,<br>locked for the phone', True, False));
  Add(OnPhone('Fingerprint or face', 'The phone puts it away behind your fingerprint, or a face unlock that Android rates as strong.'));
  Add(Message('stored', False, True));
  Add(OnComputer('Done', 'The vault file now has its second small safe.'));
  Result := '<h2>Setting it up</h2><p>You do this once, with the phone beside the computer.</p>' + Flow(Steps) +
    '<div class="note"><p><b>Why compare the number?</b> Each side works it out from everything that was sent and received. ' +
    'Somebody in between could only listen in by swapping the keys for others, and then the two numbers differ. ' +
    'Getting the same number by luck is a chance of one in a million for each try. So look at all six digits.</p></div>';
end;

function EveryUnlock: string;
var
  Steps: string;

  procedure Add(const Step: string);
  begin
    Steps := Steps + Step;
  end;

begin
  Steps := '';
  Add(OnComputer('You click', '<b>Unlock with the phone</b>. Agneta makes a new key for this one time.'));
  Add(Message('a request that only<br>this computer can make', True, False));
  Add(BothShow('4827'));
  Add(OnPhone('Touch the sensor', 'Only if you asked for this and the number is the same.'));
  Add(Message('what opens small safe&nbsp;2,<br>locked for this computer', False, True));
  Add(OnComputer('The vault opens', 'Agneta opens small safe&nbsp;2 and takes out the key of the vault.'));
  Result := '<h2>Every time you unlock</h2>' + Flow(Steps) +
    '<p>The phone waits one minute. If you cancel or do nothing, it does not send the answer and the vault stays locked.</p>';
end;

function OverTheAir: string;
begin
  Result := '<h2>What goes over the air</h2>' +
    '<div class="pair"><div class="ask"><h3 class="key">This does</h3><ul><li>the names of the computer and the phone, when you set it up</li>' +
    '<li>the public halves of keys, which anybody may see</li><li>the request to unlock</li>' +
    '<li>what opens small safe&nbsp;2, always locked for the other side</li><li>the locked vault file, if you keep your passwords on the phone</li></ul></div>' +
    '<div class="ask"><h3 class="good">This never does</h3><ul><li>your master password</li><li>your fingerprint</li><li>a password that can be read</li><li>the key of the open vault</li></ul></div></div>'
    + '<p>The two talk directly over Bluetooth. There is no account, no server and no Internet in between.</p>' + '<h2>What each one keeps</h2><table>' +
    '<tr><td class="name pc">Computer</td><td>The vault file with both small safes, and a note of which phone to ask. The note opens nothing by itself.</td></tr>' +
    '<tr><td class="name phone">Phone</td><td>What opens small safe&nbsp;2. It is locked by the phone''s own key storage, which opens it once for each check of your fingerprint or face. ' +
    'If you want your passwords there too, it keeps a copy of the locked vault file, which opens with your fingerprint or face, or the master password.</td></tr></table>';
end;

function WhatIf: string;

  procedure Add(const Part: string);
  begin
    Result := Result + Part;
  end;

begin
  Result := '';
  Add('<h2>What if ...</h2>');
  Add(Question('... the phone is lost?', '<div class="chips"><div class="chip">Unlock with the master password</div>' + ToRight +
    '<div class="chip">Set a new master password</div>' + ToRight + '<div class="chip">Set up the new phone</div></div>' +
    '<p>A new master password also makes a new key for the vault and removes the phone''s small safe. With several computers, set it on one and connect the new phone to each. The lost phone is shut out of the vault from then on. ' +
    'An old copy of the vault file still opens the old way: with the old master password, or with the lost phone and your fingerprint or face. That goes for the copy on the phone too.</p>'));
  Add(Question('... the phone is off, or not here?', '<p>Type the master password. It works without the phone, always. So do not forget it.</p>'));
  Add(Question('... somebody else adds a fingerprint or face to the phone?',
    '<p>Then Android destroys the key that guards what opens small safe&nbsp;2, and the phone opens nothing anymore. ' +
    'The same happens when you add one yourself. Unlock with the master password and set the phone up again.</p>'));
  Add(Question('... the phone shows a request I did not make?', '<p>Cancel it. The vault stays locked. Do the same when the numbers differ. ' +
    'Somebody may be at your computer, so take a look.</p>'));
  Add(Question('... somebody records the radio?', '<p>The recording is of no use. Every unlock has new keys, which both sides throw away afterwards, ' +
    'and an old answer does not fit a new request.</p>'));
  Add('<div class="ask warn"><h3>... the computer is already infected?</h3><p>Then the phone does not help, and neither does the master password. ' +
    'A harmful program that runs on your computer can read what Agneta reads. <b>No password manager can protect an open vault from that.</b> ' +
    'Clean the computer first. Then set a new master password, set up the phone again and change the passwords that matter.</p></div>');
end;

function Curious: string;

  procedure Fact(const Name, Text: string);
  begin
    Result := Result + '<tr><td class="name">' + Name + '</td><td>' + Text + '</td></tr>';
  end;

begin
  Result := '<h2>For the curious</h2><table class="soft">';
  Fact('The vault', 'AES-256-GCM and ChaCha20-Poly1305 around it, each with its own key, both made from one random key. Small safe&nbsp;1 is locked by Argon2id from the master password, small safe&nbsp;2 by a random 256-bit secret.');
  Fact('Setting up', 'An exchange of new keys, P-256 and ML-KEM-1024 together, so that a quantum computer could not open a recording later either. The computer first sends a SHA-256 hash of its half as a promise, ' + 'so nobody can pick a key to fit the number. The result is a secret that the two share from then on.');
  Fact('The request', 'A new P-256 key, marked with HMAC-SHA256 and the shared secret. The four digits come from the request itself.');
  Fact('The answer', 'AES-256-GCM. Its key comes from the one-time keys of both sides together with the shared secret, ' +
    'so a shared secret that gets out later does not open old recordings.');
  Fact('The phone', 'A key in the Android Keystore, in a separate security chip if the phone has one. It wants a strong biometric check, fingerprint or face, for each use; ' +
    'the screen PIN is not enough, nor a face unlock that only uses the camera, which a photo can fool.');
  Result := Result + '</table>';
end;

function PhoneExplainer: string;
begin
  Result := '<!DOCTYPE html><html><head><style>' + Style + '</style></head><body>' + Idea + SettingUp + EveryUnlock + OverTheAir + WhatIf + Curious + '</body></html>';
end;

end.
