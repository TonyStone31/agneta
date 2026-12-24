unit PhoneJob;

{$mode ObjFPC}{$H+}

// Asks the phone without holding up the window. The window looks at Step now
// and then; Cancel ends the job at any point.

interface

uses
  Classes, SysUtils, SyncObjs, SSockets, PhoneLink, BlueLink, PhoneNear, DiagLog;

type
  TPhoneStep = (psCalling, psNumber, psWaiting, psDone, psFailed);

  { TPhoneJob }

  TPhoneJob = class(TThread)
  private
    FLock: TCriticalSection;
    FStream: TPhoneStream;
    FAnswered: TEvent;
    FConfirmed, FNoPhone, FNoRadio, FNear, FOver: boolean;
    FStep: TPhoneStep;
    FConnected: boolean;
    FNumber, FProblem: string;
  protected
    FPhone: TPhone;
    FSecret: TBytes;
    procedure Execute; override;
    procedure Work; virtual; abstract;
    function Call(const Address: string; Service: TPhoneService = svTalk): boolean;
    procedure HangUp;
    procedure ShowNumber(const Value: string);
    procedure SetStep(Value: TPhoneStep);
    // Calls the phone. False when the job was ended meanwhile.
    function Reached: boolean;
    // 'Phone 3FA2: ' for the log, which tells two phones apart without naming them
    function Mark: string;
  public
    constructor Create(const APhone: TPhone);
    destructor Destroy; override;
    procedure Cancel;
    // Instead of Free. A call to a phone that is away takes some seconds to
    // end, and the window does not wait for it.
    procedure Drop;
    // The person compared the numbers, for a pairing.
    procedure Confirm;
    property Step: TPhoneStep read FStep;
    // The line to the phone is open; it may still be agreeing on a key.
    property Connected: boolean read FConnected;
    // Both are there from the step on that shows them.
    property Number: string read FNumber;
    property Problem: string read FProblem;
    // No phone is paired in the Bluetooth settings.
    property NoPhone: boolean read FNoPhone;
    // Nor is Bluetooth there: it is off, or missing.
    property NoRadio: boolean read FNoRadio;
    property Phone: TPhone read FPhone;
    property Secret: TBytes read FSecret;
  end;

  { TUnlockJob }

  // Secret is what opens the vault.
  TUnlockJob = class(TPhoneJob)
  protected
    procedure Work; override;
  end;

  { TSendJob }

  // Takes the vault file to the phone, or gets the one with changes from it.
  TSendJob = class(TPhoneJob)
  private
    FVault, FMerged, FTheirs, FUnread: TBytes;
    FOutcome: TDelivery;
    FAppVersion, FFileDir, FFilesProblem: string;
    FAsksApp: boolean;
    FFiles: TAttachmentFiles;
    FFilesSent, FFilesGot: integer;
    FSendingFiles: boolean;
    FFilesDone, FFilesCount: integer;
    FMoved, FToMove: int64;
    FLastMove: QWord;
    procedure FilesMoved(Sending: boolean; Done, Count: integer; Moved, ToMove: int64);
  protected
    procedure Work; override;
  public
    // Files are the attachments the vault names, and FileDir their folder:
    // once both have the same vault, the files follow.
    // Unread is a file of the phone that could not be read here; it is not fetched again.
    constructor Create(const APhone: TPhone; const AVault, AMerged: TBytes; const AFiles: TAttachmentFiles = nil; const AFileDir: string = ''; const AUnread: TBytes = nil);
    property FilesSent: integer read FFilesSent;
    // When something last went over while the files move, or 0.
    property LastMove: QWord read FLastMove;
    // How far the files are, or '' before they move. PhoneName is the phone's name.
    function FilesText(const PhoneName: string): string;
    property FilesGot: integer read FFilesGot;
    // The vault went, but the files did not.
    property FilesProblem: string read FFilesProblem;
    // For deChanges.
    property Theirs: TBytes read FTheirs;
    // The file that was offered to the phone.
    property Vault: TBytes read FVault;
    property Outcome: TDelivery read FOutcome;
    // Of the app on the phone, or '' when the call did not get that far.
    property AppVersion: string read FAppVersion;
    // The person asked on the phone for a newer app.
    property AsksApp: boolean read FAsksApp;
  end;

  { TAppJob }

  // Takes a newer version of the app to the phone.
  TAppJob = class(TPhoneJob)
  private
    FFileName, FVersion, FAppVersion: string;
    FPercent: integer;
    FSent: boolean;
    procedure ShowProgress(Percent: integer);
  protected
    procedure Work; override;
  public
    constructor Create(const APhone: TPhone; const AFileName, AVersion: string);
    property Percent: integer read FPercent;
    // False when the phone has it already.
    property Sent: boolean read FSent;
    // What the phone had before, or '' when the call did not get that far.
    property AppVersion: string read FAppVersion;
  end;

  { TNearJob }

  // Keeps a line to the phone open, and is done when the phone went away. A
  // walk with a falling signal is only told, as the phone often stays near.
  TNearJob = class(TPhoneJob)
  private
    FWatch: TLeaveWatch;
    FReason, FLeaving: string;
    FHeld: boolean;
    FNews: longint;
    FMissed: integer;        // calls in a row that found the phone without Agneta
    procedure Hold;
    procedure TellLeaving(const Why: string);
  protected
    procedure Work; override;
  public
    destructor Destroy; override;
    // True once after something was changed on the phone.
    function PhoneChanged: boolean;
    // Once after each time somebody seems to walk away with it: why, else ''.
    function Leaving: string;
    property Held: boolean read FHeld;
    // Once it is done: why the phone counts as gone.
    property Reason: string read FReason;
  end;

  { TPairingJob }

  // Looks for the app on the known phones until it is found. Phone and Secret
  // are new then, and the phone has both. A phone that is known already, by its
  // address, keeps its ID, and so the new connection replaces the earlier one.
  // How the paired phones answered in the last round.
  TPhoneAnswer = (paNone, paAway, paNotWaiting);

  TPairingJob = class(TPhoneJob)
  private
    FSaidNotWaiting: boolean;
    FBefore: TPhones;
    FNames: string;
    // of the phone being asked, and of the whole last round
    FHeard, FAnswer: TPhoneAnswer;
    function Pair(const Known: TKnownPhone): boolean;
  protected
    procedure Work; override;
  public
    constructor Create(const Before: TPhones);
    // The names of the phones paired in the system's settings, for the screen.
    function Names: string;
    property Answer: TPhoneAnswer read FAnswer;
  end;

implementation

uses
  StrUtils, VaultCrypt;

function ComputerName: string;
begin
  Result := '';
  {$IFDEF UNIX}
  if FileExists('/etc/hostname') then
    Result := Trim(BytesToText(ReadFileBytes('/etc/hostname')));
  {$ENDIF}
  if Result = '' then
    Result := GetEnvironmentVariable('COMPUTERNAME');
  if Result = '' then
    Result := 'the computer';
end;

{ TPhoneJob }

constructor TPhoneJob.Create(const APhone: TPhone);
begin
  FPhone := APhone;
  FLock := TCriticalSection.Create;
  FAnswered := TEvent.Create(nil, True, False, '');
  inherited Create(False);
end;

destructor TPhoneJob.Destroy;
begin
  Cancel;
  inherited Destroy;
  if FSecret <> nil then
    FillChar(FSecret[0], Length(FSecret), 0);
  FStream.Free;
  FAnswered.Free;
  FLock.Free;
end;

var
  // what the last job that stopped said; a short string, as jobs may write it
  // at the same time, which at worst says a line twice
  LastStop: shortstring;

procedure TPhoneJob.Execute;
var
  Said: string;
begin
  try
    Work;
    if not Terminated then
      SetStep(psDone);
  except
    on E: Exception do
    begin
      // the message may name the phone, so only what kind of fault it was
      // the place in the program, for the debug symbols of this build; once
      // while it is the same, as a job that fails at once is started again
      Said := Format('%s%s stopped: %s at +%x.', [Mark, ClassName, E.ClassName, PtrUInt(ExceptAddr) - PtrUInt(HInstance)]);
      // and what the system said about the line
      if (E is EStreamError) and (FStream <> nil) and (FStream.LastError <> 0) then
        Said := Format('%s Socket error %d.', [Said, FStream.LastError]);
      if Said <> LastStop then
        Diag(Said);
      LastStop := Said;
      if E is EStreamError then
        FProblem := 'The connection to the phone ended.'
      else
        FProblem := E.Message;
      SetStep(psFailed);
    end;
  end;
  HangUp;
  FLock.Enter;
  FOver := True;
  FLock.Leave;
end;

function TPhoneJob.Call(const Address: string; Service: TPhoneService): boolean;
var
  Fresh: TPhoneStream;
begin
  HangUp;
  Fresh := CallPhone(Address, Service, FNear);
  FLock.Enter;
  try
    FStream := Fresh;
    if Terminated and (FStream <> nil) then
      FStream.Wake;
  finally
    FLock.Leave;
  end;
  Result := Fresh <> nil;
  WriteBarrier;
  FConnected := Result;
end;

procedure TPhoneJob.HangUp;
begin
  FLock.Enter;
  try
    FreeAndNil(FStream);
  finally
    FLock.Leave;
  end;
end;

procedure TPhoneJob.SetStep(Value: TPhoneStep);
begin
  WriteBarrier;
  FStep := Value;
end;

procedure TPhoneJob.ShowNumber(const Value: string);
begin
  FNumber := Value;
  SetStep(psNumber);
end;

function TPhoneJob.Mark: string;
begin
  Result := 'Phone: ';
  if Length(FPhone.ID) >= 2 then
    Result := Format('Phone %.2X%.2X: ', [FPhone.ID[0], FPhone.ID[1]]);
end;

function TPhoneJob.Reached: boolean;
begin
  if not Call(FPhone.Address) and not Terminated then
    raise EPhone.CreateFmt('%s was not reached. Is it near, with Bluetooth on?', [FPhone.Name]);
  Result := not Terminated;
end;

procedure TPhoneJob.Cancel;
begin
  Terminate;
  FLock.Enter;
  try
    if FStream <> nil then
      FStream.Wake;
  finally
    FLock.Leave;
  end;
  FAnswered.SetEvent;
end;

procedure TPhoneJob.Drop;
var
  Over: boolean;
begin
  if Self = nil then
    Exit;
  Cancel;
  FLock.Enter;
  Over := FOver;
  if not Over then
    FreeOnTerminate := True;
  FLock.Leave;
  if Over then
    Free;
end;

procedure TPhoneJob.Confirm;
begin
  FConfirmed := True;
  FAnswered.SetEvent;
end;

{ TUnlockJob }

procedure TUnlockJob.Work;
var
  Request: TPhoneRequest;
begin
  if not Reached then
    Exit;
  Request := TPhoneRequest.Create(FPhone);
  try
    ShowNumber(Request.Number);
    FSecret := Request.Ask(FStream);
  finally
    Request.Free;
  end;
end;

{ TSendJob }

constructor TSendJob.Create(const APhone: TPhone; const AVault, AMerged: TBytes; const AFiles: TAttachmentFiles; const AFileDir: string; const AUnread: TBytes);
begin
  FUnread := AUnread;
  FVault := AVault;
  FMerged := AMerged;
  FFiles := AFiles;
  FFileDir := AFileDir;
  inherited Create(APhone);
end;

procedure TSendJob.FilesMoved(Sending: boolean; Done, Count: integer; Moved, ToMove: int64);
begin
  FSendingFiles := Sending;
  FFilesDone := Done;
  FFilesCount := Count;
  FMoved := Moved;
  FToMove := ToMove;
  FLastMove := GetTickCount64;
end;

function TSendJob.FilesText(const PhoneName: string): string;
const
  MB = 1024 * 1024;
begin
  if (FLastMove = 0) or (FFilesCount = 0) then
    Exit('');
  if not FSendingFiles then
    Exit(Format('Files from %s: %d of %d', [PhoneName, FFilesDone + 1, FFilesCount]));
  Result := Format('Files to %s: %d of %d', [PhoneName, FFilesDone + 1, FFilesCount]);
  if FToMove >= MB then
    Result := Result + Format(', %d of %d MB', [FMoved div MB, (FToMove + MB - 1) div MB]);
end;

procedure TSendJob.Work;
begin
  if not Reached then
    Exit;
  FOutcome := SendVault(FStream, FPhone, FVault, FMerged, FTheirs, FAppVersion, FAsksApp, FUnread);
  // an app before 0.7.26 hangs up; that is no reason to call the vault failed
  if (FOutcome in [deSent, deSame]) and (FFiles <> nil) and (FFileDir <> '') and Reached then
  try
    SyncFiles(FStream, FPhone, FFiles, FFileDir, FFilesSent, FFilesGot, @FilesMoved);
  except
    on E: Exception do
      if E is EStreamError then
        FFilesProblem := 'The connection to the phone ended.'
      else
        FFilesProblem := E.Message;
  end;
end;

{ TAppJob }

constructor TAppJob.Create(const APhone: TPhone; const AFileName, AVersion: string);
begin
  FFileName := AFileName;
  FVersion := AVersion;
  inherited Create(APhone);
end;

procedure TAppJob.ShowProgress(Percent: integer);
begin
  FPercent := Percent;
end;

procedure TAppJob.Work;
var
  App: TBytes;
begin
  App := ReadFileBytes(FFileName);
  if Reached then
    FSent := SendApp(FStream, FPhone, App, FVersion, @ShowProgress, FAppVersion);
end;

{ TNearJob }

destructor TNearJob.Destroy;
begin
  inherited Destroy;
  FWatch.Free;
end;

function TNearJob.PhoneChanged: boolean;
begin
  Result := InterlockedExchange(FNews, 0) <> 0;
end;

function TNearJob.Leaving: string;
begin
  FLock.Enter;
  try
    Result := FLeaving;
    FLeaving := '';
  finally
    FLock.Leave;
  end;
end;

procedure TNearJob.TellLeaving(const Why: string);
begin
  Diag(Mark + Why + '; the line stays.');
  FWatch.Told;
  FLock.Enter;
  try
    FLeaving := Why;
    UniqueString(FLeaving);
  finally
    FLock.Leave;
  end;
end;

// Returns when the line ends.
procedure TNearJob.Hold;
const
  LookEvery = 2000;
var
  Line: TPhoneLine;
  Level: integer;
  Since: QWord;
  Why: string;
begin
  Line := TPhoneLine.Create(FStream, FPhone);
  Since := GetTickCount64;
  try
    FWatch.Here;
    FHeld := True;
    Diag(Mark + 'the line is held.');
    FMissed := 0;
    while not Terminated do
    begin
      if FStream.HasNews(LookEvery) then
        case Line.News of
          'walking': FWatch.Walking(GetTickCount64);
          'changed': InterlockedExchange(FNews, 1);
        end
      else if PhoneSignal(FPhone.Address, Level) then
        FWatch.Signal(Level, GetTickCount64);
      Why := FWatch.Gone(GetTickCount64);
      if Why <> '' then
        TellLeaving(Why);
    end;
  finally
    FHeld := False;
    Line.Free;
    DiagFmt('%sthe line ended after %d s%s.', [Mark, (GetTickCount64 - Since) div 1000, IfThen(Terminated, ', closed here', '')]);
  end;
end;

procedure TNearJob.Work;
const
  AppMissing = 10 * 60000;
  // it may only be starting again, after an update for example
  FirstPauses: array[0..2] of integer = (10000, 30000, 60000);
  NotYetHere = 2 * 60000;
  Soon = 2000;
var
  Pause: integer;

  function NextPause: integer;
  begin
    Result := AppMissing;
    if FMissed <= High(FirstPauses) then
      Result := FirstPauses[FMissed];
    Inc(FMissed);
  end;

begin
  FWatch := TLeaveWatch.Create;
  while not Terminated do
  begin
    Pause := Soon;
    try
      if Call(FPhone.Address, svHold) and not Terminated then
        Hold
      else if FNear then
      begin
        Pause := NextPause;
        DiagFmt('%sit answers, but its Agneta does not; again in %d seconds.', [Mark, Pause div 1000]);
      end;
    except
      on E: EStreamError do
        Diag(Mark + 'the line broke: ' + E.Message);
      on E: EPhone do
      begin
        Diag(Mark + E.Message);
        Pause := NextPause;
      end;
    end;
    HangUp;
    if Terminated or (FReason <> '') then
      Exit;
    // when the phone itself answers, only its Agneta is not running
    if Pause > Soon then
      FWatch.Here
    else
      FWatch.Lost(GetTickCount64);
    FReason := FWatch.Gone(GetTickCount64);
    if FReason <> '' then
      Exit;
    if not FWatch.Seen then
      Pause := NotYetHere;
    FAnswered.WaitFor(Pause);
  end;
end;

{ TPairingJob }

constructor TPairingJob.Create(const Before: TPhones);
begin
  FBefore := Copy(Before);
  inherited Create(Default(TPhone));
end;

procedure TPairingJob.Work;
var
  Known: TKnownPhones;
  I: integer;
  Found: string;
  Heard: TPhoneAnswer;
begin
  while not Terminated do
  begin
    Known := KnownPhones;
    FNoPhone := Length(Known) = 0;
    FNoRadio := FNoPhone and not BluetoothWorks;
    Found := '';
    for I := 0 to High(Known) do
      Found := Found + IfThen(Found <> '', ', ') + CleanName(Known[I].Name);
    FLock.Enter;
    FNames := Found;
    FLock.Leave;
    Heard := paNone;
    for I := 0 to High(Known) do
    begin
      FHeard := paNone;
      if not Terminated and Pair(Known[I]) then
        Exit;
      // one phone that answers says more than the ones that are away
      if FHeard > Heard then
        Heard := FHeard;
    end;
    FAnswer := Heard;
    FAnswered.WaitFor(1500);
  end;
end;

function TPairingJob.Names: string;
begin
  FLock.Enter;
  Result := FNames;
  FLock.Leave;
end;

// False when Agneta does not wait for a computer there.
function TPairingJob.Pair(const Known: TKnownPhone): boolean;
var
  Pairing: TPairing;
  Before: TPhone;
begin
  Result := False;
  if not Call(Known.Address) or Terminated then
  begin
    // reached, but Agneta does not listen there, counts as not waiting
    if FNear then
      FHeard := paNotWaiting
    else
      FHeard := paAway;
    Exit;
  end;
  try
    Pairing := TPairing.Create(FStream, ComputerName);
  except
    on EStreamError do
    begin
      FHeard := paNotWaiting;
      if not FSaidNotWaiting then
        Diag('Phone: its Agneta does not wait for a computer.');
      FSaidNotWaiting := True;
      Exit;
    end;
  end;
  Diag('Phone: pairing; the number is shown.');
  try
    FPhone.ID := nil;
    for Before in FBefore do
      if SameText(Before.Address, Known.Address) then
        FPhone.ID := Before.ID;
    FPhone.Name := Pairing.PhoneName;
    FPhone.Address := Known.Address;
    if FPhone.ID = nil then
    begin
      FPhone.ID := RandomBytes(16);
      // a second try takes the place of this one on the phone
      Insert(FPhone, FBefore, Length(FBefore));
    end;
    FSecret := RandomBytes(32);
    ShowNumber(Pairing.Number);
    FAnswered.WaitFor(INFINITE);
    if Terminated or not FConfirmed then
      Exit;
    SetStep(psWaiting);
    Pairing.SendSecret(FPhone.ID, FSecret);
    FPhone.ChannelKey := Pairing.ChannelKey;
    Diag('Phone: paired; the phone stored the secret.');
    Result := True;
  finally
    Pairing.Free;
  end;
end;

end.
