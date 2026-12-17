unit frmnewmasterpasswordu;

{$mode ObjFPC}{$H+}

// Choosing a master password, and what it does for the vault.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Dialogs, InkEdit, InkLabel, InkPage, InfoBar, StrengthBar;

type

  { TfrmNewMasterPassword }

  TfrmNewMasterPassword = class(TForm)
    btnCancel: TButton;
    btnConfirm: TButton;
    edtMasterPassword1: TInkEdit;
    edtMasterPassword2: TInkEdit;
    lblGuessing: TInkLabel;
    lblPassword1: TLabel;
    lblPassword2: TLabel;
    lblStrength: TLabel;
    lblTitle: TLabel;
    pbStrength: TPaintBox;
    pnlInfo: TPanel;
    pnlLowBtns: TPanel;
    pgFacts: TInkPage;
    procedure btnConfirmClick(Sender: TObject);
    procedure edtMasterPassword1Change(Sender: TObject);
    procedure edtMasterPassword2Change(Sender: TObject);
    procedure edtMasterPasswordKeyPress(Sender: TObject; var Key: char);
    procedure FormCreate(Sender: TObject);
    procedure pbStrengthPaint(Sender: TObject);
  private
    FBar: TInfoBar;
    FWarnedAbout: string;
    procedure ShowFacts;
  public
    function GetMasterPassword: string;
  end;

implementation

{$R *.lfm}

uses
  Math, CoreProcs, VaultCrypt;

const
  MinMasterLength = 8;
  // below this a password is only taken after a warning
  EnoughBits = 50;
  // No card does more: each guess moves the 256 MB through its memory several
  // times, and that memory passes about 1000 GB in a second.
  CardGuesses = 250;
  // plain SHA-256 on the same card
  PlainGuesses = 2.2E10;
  Cards = 1000;

  { TfrmNewMasterPassword }

procedure TfrmNewMasterPassword.FormCreate(Sender: TObject);
begin
  FBar := TInfoBar.Create(Self);
  FBar.Control := pnlInfo;
  FBar.ShowCloseButton := False;
  ShowFacts;
  edtMasterPassword1Change(nil);
end;

procedure TfrmNewMasterPassword.ShowFacts;
var
  Html: string;

  procedure Add(const ATitle, AText: string);
  begin
    Html := Html + '<h3>' + ATitle + '</h3><p>' + AText + '</p>';
  end;

  // a table row: what guessing takes with and without the slow step
  procedure Row(const AName: string; Bits: double);
  begin
    Html := Html + Format('<tr><td>%s</td><td>%s</td><td><b>%s</b></td></tr>', [AName, GuessTime(Bits, Cards * PlainGuesses), GuessTime(Bits, Cards * CardGuesses)]);
  end;

begin
  Html := '';
  Add('A new password, only for Agneta', 'It unlocks every password you keep here, so make a new one: not the one of your email, and not the PIN of your phone. ' +
    'Four or five words picked at random work well. <b>Write it on paper</b> and keep that at home, somewhere safe.');
  Add('Your password is the only key',
    'Agneta does not keep it anywhere, not even scrambled. There is no reset and no back door. <b>Forget it, and the vault stays shut for you too.</b>');
  Add('Every guess is made slow', Format('<b>Argon2id</b> turns the password into the key. It fills <b>%d MB</b> of memory and goes over it <b>%d times</b>, ' +
    'which took <b>%d milliseconds</b> on this computer. You wait for that once. Whoever steals the file has to do it for every single guess.',
    [KdfMemoryKB div 1024, KdfPasses, KeyMilliseconds]));
  Add('What that is worth', Format('A fast graphics card tries 22 billion plain SHA-256 hashes in a second. With Argon2id its memory ' +
    'is the limit: %d guesses a second at the very most. This is how long %d such cards need on average:', [CardGuesses, Cards]));
  Html := Html + '<table><tr><th>Password</th><th>Plain SHA-256</th><th>Agneta</th></tr>';
  Row('8 random characters', 8 * Log2(95));
  Row('10 random characters', 10 * Log2(95));
  Row('4 random words', 4 * 13);
  Row('5 random words', 5 * 13);
  Row('6 random words', 6 * 13);
  Html := Html + '</table>';
  Add('Length beats everything', 'One more random character makes the work up to <b>95 times</b> longer, one more random word about <b>8000 times</b>. ' +
    'Words that have nothing to do with each other are easy to keep in mind and hard to guess. Names, dates, songs and sayings are tried first.');
  Add('What the key locks', 'The whole vault, sealed twice, with <b>AES-256-GCM</b> and <b>ChaCha20-Poly1305</b>: names, addresses and notes as well as passwords. ' +
    'Should one of the two ever fail, the other still holds. Trying keys instead of ' +
    'passwords is hopeless, as their number has 78 digits. The seal also shows any change: if one bit of the file differs, it does not open.');
  Add('No two files alike', 'Each save mixes new random numbers in. Tables worked out beforehand are useless, and nobody can tell from two copies what changed.');
  Add('What it cannot do', 'It does not help against somebody at your unlocked vault, or a program on this computer that reads the keyboard. ' +
    'A master password used anywhere else is only as safe as that other place.');
  pgFacts.LoadHTML(Html);
end;

procedure TfrmNewMasterPassword.btnConfirmClick(Sender: TObject);
var
  Password: string;
begin
  Password := edtMasterPassword1.Text;
  if Length(Password) < MinMasterLength then
  begin
    FBar.Show(Format('The master password needs at least %d characters.', [MinMasterLength]), mtWarning, [], 'check');
    edtMasterPassword1.SetFocus;
    Exit;
  end;
  if Password <> edtMasterPassword2.Text then
  begin
    FBar.Show('The two passwords differ.', mtWarning, [], 'check');
    edtMasterPassword2.SelectAll;
    edtMasterPassword2.SetFocus;
    Exit;
  end;
  if (GuessBits(Password) < EnoughBits) and (FWarnedAbout <> Password) then
  begin
    FWarnedAbout := Password;
    FBar.Show('This one can be guessed. Make it longer, or confirm again to use it.', mtWarning, [], 'check');
    Exit;
  end;
  ModalResult := mrOk;
end;

procedure TfrmNewMasterPassword.edtMasterPassword1Change(Sender: TObject);
var
  Password: string;
begin
  Password := edtMasterPassword1.Text;
  lblStrength.Caption := StrengthText(Password);
  if Password = '' then
    lblGuessing.Caption := 'Type one to see how long guessing it would take.'
  else
    lblGuessing.Caption := Format('To guess it, %d graphics cards need<br><b>%s</b> with Agneta,<br><b>%s</b> with plain SHA-256.',
      [Cards, GuessTime(GuessBits(Password), Cards * CardGuesses), GuessTime(GuessBits(Password), Cards * PlainGuesses)]);
  pbStrength.Invalidate;
  edtMasterPassword2Change(nil);
end;

// Says while typing whether the two are the same, not only at the end.
procedure TfrmNewMasterPassword.edtMasterPassword2Change(Sender: TObject);
var
  Again: string;
begin
  // the boxes can speak up while the window is still being read in
  if FBar = nil then
    Exit;
  Again := edtMasterPassword2.Text;
  if Again = '' then
    FBar.Hide('check')
  else if Again = edtMasterPassword1.Text then
    FBar.Show('The two are the same.', mtInformation, [], 'check')
  // still on the way there
  else if (Length(Again) < Length(edtMasterPassword1.Text)) and (Copy(edtMasterPassword1.Text, 1, Length(Again)) = Again) then
    FBar.Hide('check')
  else
    FBar.Show('The two passwords differ.', mtWarning, [], 'check');
end;

procedure TfrmNewMasterPassword.pbStrengthPaint(Sender: TObject);
begin
  DrawStrength(pbStrength, edtMasterPassword1.Text);
end;

procedure TfrmNewMasterPassword.edtMasterPasswordKeyPress(Sender: TObject; var Key: char);
begin
  if Key = #13 then
  begin
    Key := #0;
    if Sender = edtMasterPassword1 then
      edtMasterPassword2.SetFocus
    else
      btnConfirmClick(nil);
  end;
end;

function TfrmNewMasterPassword.GetMasterPassword: string;
begin
  Result := edtMasterPassword1.Text;
end;

end.
