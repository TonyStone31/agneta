unit frmphoneu;

{$mode ObjFPC}{$H+}

// Connecting the phone: first how it works, then the steps.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, InkLabel, InkPage,
  PhoneJob, PhoneLink;

type

  { TfrmPhone }

  TfrmPhone = class(TForm)
    btnCancel: TButton;
    btnNext: TButton;
    btnDifferent: TButton;
    btnBluetooth: TButton;
    lblNumber: TLabel;
    lblState: TLabel;
    lblSteps: TInkLabel;
    nbPages: TNotebook;
    pgExplain: TPage;
    pgNumber: TPage;
    pgSteps: TPage;
    inkExplain: TInkPage;
    lblCompare: TLabel;
    lblSearch: TLabel;
    pnlLowBtns: TPanel;
    tmrLook: TTimer;
    procedure btnDifferentClick(Sender: TObject);
    procedure btnBluetoothClick(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure btnNextClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure tmrLookTimer(Sender: TObject);
  private
    FJob: TPairingJob;
    FFetch: TSendJob;
    FNoteUntil: QWord;
    // while the phone is asked to let this computer in
    FFetchAt, FWaitUntil: QWord;
    // the person chose the master password over Allow on the phone
    FUseMaster: boolean;
    procedure ShowFetching;
    function PhoneName: string;
    procedure Note(const AText: string);
    function LetIn: boolean;
    procedure StartLooking;
    procedure ShowSteps;
    procedure ShowLooking;
  public
    // Both are there after mrOk, and the phone has stored them.
    Phone: TPhone;
    Secret: TBytes;
    // For a new computer: gets the vault from the phone too.
    Fetches: boolean;
    Vault: TBytes;
    // Those this computer knows already.
    Known: TPhones;
  end;

implementation

{$R *.lfm}

uses
  {$IFDEF UNIX}Process, FileUtil,{$ENDIF} LCLIntf, PhoneExplain, BlueLink, VaultCrypt, DiagLog;

  { TfrmPhone }

procedure TfrmPhone.FormCreate(Sender: TObject);
begin
  inkExplain.LoadHTML(PhoneExplainer);
  nbPages.PageIndex := pgExplain.PageIndex;
  btnDifferent.Visible := False;
end;

// Copying the vault to a new computer goes straight to the steps; the page
// about how the phone keeps it safe is for unlocking with it.
procedure TfrmPhone.FormShow(Sender: TObject);
begin
  if Fetches and (nbPages.PageIndex = pgExplain.PageIndex) then
    ShowSteps;
end;

// Where phone and computer are paired.
procedure TfrmPhone.btnBluetoothClick(Sender: TObject);
{$IFDEF UNIX}
const
  Settings: array[0..4] of string = ('cinnamon-settings bluetooth', 'gnome-control-center bluetooth',
    'systemsettings kcm_bluetooth', 'blueman-manager', 'mate-bluetooth-properties');
var
  Line: string;
  Parts: TStringArray;
  Run: TProcess;
{$ENDIF}
begin
  {$IFDEF WINDOWS}
  OpenURL('ms-settings:bluetooth');
  {$ENDIF}
  {$IFDEF DARWIN}
  OpenURL('x-apple.systempreferences:com.apple.preferences.Bluetooth');
  {$ENDIF}
  {$IF DEFINED(UNIX) and not DEFINED(DARWIN)}
  for Line in Settings do
  begin
    Parts := Line.Split(' ');
    if FindDefaultExecutablePath(Parts[0]) = '' then
      Continue;
    Run := TProcess.Create(nil);
    try
      Run.Executable := FindDefaultExecutablePath(Parts[0]);
      if Length(Parts) > 1 then
        Run.Parameters.Add(Parts[1]);
      Run.Execute;
    finally
      Run.Free;
    end;
    Exit;
  end;
  {$ENDIF}
end;

procedure TfrmPhone.FormDestroy(Sender: TObject);
begin
  FJob.Drop;
  FFetch.Drop;
end;

procedure TfrmPhone.btnNextClick(Sender: TObject);
begin
  if nbPages.PageIndex = pgExplain.PageIndex then
    ShowSteps
  else if Vault <> nil then
    // the master password then
    ModalResult := mrOk
  else if FFetch <> nil then
  begin
    // the vault is still on its way; the window closes when it is here
    FUseMaster := True;
    btnNext.Visible := False;
    lblState.Caption := 'Getting your passwords from the phone. Then type your master password.';
  end
  else if (FJob <> nil) and (FJob.Step = psNumber) then
  begin
    FJob.Confirm;
    btnNext.Visible := False;
    btnDifferent.Visible := False;
    lblState.Caption := 'Now confirm it on the phone, with your fingerprint or face.';
  end;
end;

procedure TfrmPhone.btnDifferentClick(Sender: TObject);
begin
  ShowSteps;
  Note('The numbers differ, so nothing was connected. Somebody may be listening in. Try again somewhere else.');
end;

// The vault has a way in for this computer, which the phone put there.
function TfrmPhone.LetIn: boolean;
var
  Lock: TVaultLock;
  Key: TSecurityKey;
begin
  Result := False;
  if Vault = nil then
    Exit;
  try
    Lock := ReadLock(Vault);
  except
    Exit;
  end;
  for Key in Lock.Keys do
    if (Key.Kind = kkPhone) and SameBytes(Key.Credential, Phone.ID) then
      Exit(True);
end;

procedure TfrmPhone.ShowSteps;
begin
  lblSteps.Caption := '<b>1.</b> Pair the phone with this computer in the Bluetooth settings, as you would a headset.<br><br>' +
    '<b>2.</b> In Agneta on the phone, tap <b>Connect a computer</b> under <b>Settings</b>. On a phone without passwords yet, it is <b>Get my vault from a computer</b> on the first screen.';
  btnNext.Visible := False;
  btnDifferent.Visible := False;
  nbPages.PageIndex := pgSteps.PageIndex;
  StartLooking;
end;

// What the search finds so far, and the way to the Bluetooth settings when
// they are the next step.
procedure TfrmPhone.ShowLooking;
var
  Names: string;
begin
  Names := FJob.Names;
  btnBluetooth.Visible := FJob.NoRadio or FJob.NoPhone;
  if FJob.NoRadio then
    lblSearch.Caption := 'Bluetooth is off or missing on this computer. Turn it on in the Bluetooth settings.'
  else if FJob.NoPhone then
    lblSearch.Caption := 'No phone is paired with this computer yet. Pair it in the Bluetooth settings, then come back here.'
  else if FJob.Answer = paNotWaiting then
    lblSearch.Caption := Format('Found %s, but Agneta there is not waiting. Tap Connect a computer on the phone.', [Names])
  else if FJob.Answer = paAway then
    lblSearch.Caption := Format('Looking for %s... Is it near, with Bluetooth on?', [Names])
  else
    lblSearch.Caption := Format('Looking for %s...', [Names]);
end;

// The phone asks about Allow as soon as the numbers agree, so the computer says
// so then, and the master password is a way on from the start.
procedure TfrmPhone.ShowFetching;
begin
  lblCompare.Caption := 'Getting your passwords from the phone...';
  lblNumber.Visible := False;
  lblState.Caption := Format('On %s, tap Allow, and this computer opens them with the phone. Or use your master password instead.', [PhoneName]);
  btnNext.Caption := 'Use my master password';
  btnNext.AutoSize := True;
  btnNext.Visible := True;
end;

// The name the phone gave, once it has answered; one without a name is 'phone'.
function TfrmPhone.PhoneName: string;
begin
  Result := 'the phone';
  if (FJob <> nil) and (FJob.Phone.Name <> '') and (FJob.Phone.Name <> 'phone') then
    Result := FJob.Phone.Name;
end;

// Says why it starts over, and leaves time to read that.
procedure TfrmPhone.Note(const AText: string);
begin
  lblSearch.Caption := AText;
  FNoteUntil := GetTickCount64 + 8000;
end;

procedure TfrmPhone.StartLooking;
begin
  FJob.Drop;
  FJob := nil;
  FFetch.Drop;
  FFetch := nil;
  FUseMaster := False;
  FJob := TPairingJob.Create(Known);
  tmrLook.Enabled := True;
end;

procedure TfrmPhone.tmrLookTimer(Sender: TObject);
var
  Problem: string;
begin
  if FJob = nil then
    Exit;
  if FFetch <> nil then
  begin
    if (FFetch.Step = psFailed) and (Vault = nil) then
    begin
      Problem := FFetch.Problem;
      Diag('Phone: the vault did not come.');
      ShowSteps;
      Note(Problem);
    end
    else if FFetch.Step in [psDone, psFailed] then
    begin
      // nothing comes when the phone has the same as this computer
      if (FFetch.Step = psDone) and (FFetch.Theirs <> nil) then
        Vault := FFetch.Theirs;
      if LetIn or FUseMaster or (GetTickCount64 > FWaitUntil) then
      begin
        if LetIn then
          Diag('Phone: the vault is here, and the phone let this computer in.')
        else if FUseMaster then
          Diag('Phone: the vault is here; the master password was chosen over Allow.')
        else
          Diag('Phone: the vault is here; no answer to Allow on the phone.');
        tmrLook.Enabled := False;
        ModalResult := mrOk;
        Exit;
      end;
      // the phone asks whether this computer may open them; then again
      FFetch.Drop;
      FFetch := nil;
      FFetchAt := GetTickCount64 + 2000;
      lblCompare.Caption := 'Your passwords are here.';
    end;
    Exit;
  end;
  if GetTickCount64 < FFetchAt then
    Exit;
  case FJob.Step of
    psCalling:
      if nbPages.PageIndex = pgNumber.PageIndex then
      begin
        ShowSteps;
        Note('The phone stopped. Tap "Connect a computer" there again.');
      end
      else if GetTickCount64 < FNoteUntil then
        Exit
      else
        ShowLooking;
    psNumber:
      if nbPages.PageIndex <> pgNumber.PageIndex then
      begin
        lblCompare.Caption := Format('Does %s show this number too?', [PhoneName]);
        lblNumber.Caption := Copy(FJob.Number, 1, 3) + ' ' + Copy(FJob.Number, 4, 3);
        lblNumber.Visible := True;
        lblState.Caption := '';
        btnNext.Caption := 'Yes, it is the same';
        btnNext.Visible := True;
        btnDifferent.Visible := True;
        nbPages.PageIndex := pgNumber.PageIndex;
      end;
    psWaiting: ;
    psDone:
    begin
      Phone := FJob.Phone;
      Secret := Copy(FJob.Secret);
      // a second try takes the place of this one on the phone
      Insert(Phone, Known, 0);
      if Fetches then
      begin
        if Vault = nil then
        begin
          ShowFetching;
          FWaitUntil := GetTickCount64 + 180000;
          FFetch := TSendJob.Create(Phone, nil, nil);
        end
        else
        begin
          // the vault comes again only when Allow changed it on the phone;
          // the same one is never sent back from here
          FFetch := TSendJob.Create(Phone, Vault, Sha256(Vault));
        end;
        Exit;
      end;
      tmrLook.Enabled := False;
      ModalResult := mrOk;
    end;
    psFailed:
    begin
      Problem := FJob.Problem;
      ShowSteps;
      Note(Problem);
    end;
  end;
end;

end.
