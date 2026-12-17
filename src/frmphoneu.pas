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
    procedure Note(const AText: string);
    function LetIn: boolean;
    procedure StartLooking;
    procedure ShowSteps;
  public
    // Both are there after mrOk, and the phone has stored them.
    Phone: TPhone;
    Secret: TBytes;
    // For a new computer: gets the vault from the phone too.
    Fetches: boolean;
    Vault: TBytes;
    // The ID this computer had on the phone before, or nil.
    KnownID: TBytes;
  end;

implementation

{$R *.lfm}

uses
  PhoneExplain, VaultCrypt, DiagLog;

  { TfrmPhone }

procedure TfrmPhone.FormCreate(Sender: TObject);
begin
  inkExplain.LoadHTML(PhoneExplainer);
  nbPages.PageIndex := pgExplain.PageIndex;
  btnDifferent.Visible := False;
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
  else if (FJob <> nil) and (FJob.Step = psNumber) then
  begin
    FJob.Confirm;
    btnNext.Visible := False;
    btnDifferent.Visible := False;
    lblState.Caption := 'Say yes on the phone too, with your fingerprint or face.';
  end;
end;

procedure TfrmPhone.btnDifferentClick(Sender: TObject);
begin
  ShowSteps;
  Note('Nothing was set up. Somebody may be in between; try again in another place.');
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
  lblSteps.Caption := '<b>1. Have the newest app on the phone.</b> If it is not there yet, close this and get it first.<br><br>' +
    '<b>2. Pair phone and computer</b> in the Bluetooth settings, as you would a headset.<br><br>' +
    '<b>3. Open Agneta on the phone</b> and tap <b>Connect a computer with Agneta</b>. If your passwords are there already, it is under <b>Settings</b> in the menu.';
  btnNext.Visible := False;
  btnDifferent.Visible := False;
  nbPages.PageIndex := pgSteps.PageIndex;
  StartLooking;
end;

// Says why it starts over, and leaves time to read that.
procedure TfrmPhone.Note(const AText: string);
begin
  lblSearch.Caption := AText;
  FNoteUntil := GetTickCount64 + 8000;
end;

procedure TfrmPhone.StartLooking;
var
  Known: TPhone;
begin
  FJob.Drop;
  FJob := nil;
  FFetch.Drop;
  FFetch := nil;
  Known := Default(TPhone);
  Known.ID := KnownID;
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
      if FFetch.Step = psDone then
        Vault := FFetch.Theirs;
      if LetIn or (GetTickCount64 > FWaitUntil) then
      begin
        if LetIn then
          Diag('Phone: the vault is here, and the phone let this computer in.')
        else
          Diag('Phone: the vault is here; no answer to Allow on the phone.');
        tmrLook.Enabled := False;
        ModalResult := mrOk;
        Exit;
      end;
      // the phone asks whether this computer may open them; then again
      FFetch.Drop;
      FFetch := nil;
      FFetchAt := GetTickCount64 + 4000;
      lblState.Caption := 'Your passwords are here. On the phone, tap Allow, and this computer opens them with the phone. Or type the master password once.';
      btnNext.Caption := 'Use the master password';
      btnNext.Visible := True;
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
        Note('The phone stopped. Tap "Connect a computer with Agneta" there again.');
      end
      else if GetTickCount64 < FNoteUntil then
        Exit
      else if FJob.NoRadio then
        lblSearch.Caption := 'Bluetooth is off or missing on this computer. Turn it on in the system settings.'
      else if FJob.NoPhone then
        lblSearch.Caption := 'No phone is paired in the Bluetooth settings yet.'
      else
        lblSearch.Caption := 'Looking for the phone...';
    psNumber:
      if nbPages.PageIndex <> pgNumber.PageIndex then
      begin
        lblCompare.Caption := 'Does the phone show this number too?';
        lblNumber.Caption := Copy(FJob.Number, 1, 3) + ' ' + Copy(FJob.Number, 4, 3);
        lblState.Caption := '';
        btnNext.Caption := 'It is the same';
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
      KnownID := Phone.ID;
      if Fetches then
      begin
        if Vault = nil then
        begin
          lblState.Caption := 'Getting your passwords from the phone...';
          FWaitUntil := GetTickCount64 + 180000;
        end;
        FFetch := TSendJob.Create(Phone, nil, nil);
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
