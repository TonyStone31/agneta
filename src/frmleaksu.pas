unit frmleaksu;

{$mode objfpc}{$H+}

// The email addresses in the vault and the known leaks they are in, with a
// column for each service that is asked. Nothing is asked before a click.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, ExtCtrls, StdCtrls, LCLType, LCLIntf, InkLabel, InkMemo, InkMarkdown, LeakLookup;

type

  { TfrmLeaks }

  TfrmLeaks = class(TForm)
    btnAll: TButton;
    lblInfo: TLabel;
    lblLeakCheck: TLabel;
    lblResult: TInkLabel;
    lblXposedOrNot: TLabel;
    mmoAddresses: TInkMemo;
    mmoHead: TInkMemo;
    mmoLeaks: TInkMemo;
    pnlLinks: TPanel;
    Splitter: TSplitter;
    procedure btnAllClick(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure FormResize(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure LinkClick(Sender: TObject);
    procedure mmoAddressesLinkClick(Sender: TObject; LineIndex: integer; const LinkName: string);
    procedure mmoAddressesMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure mmoAddressesMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
  private
    FItems: array of TLookup;  // in the order of the list
    FChosen: integer;          // the one whose leaks are shown, or -1
    FQueue: TStringList;       // addresses still to be asked about
    FThread: TLookupThread;
    FAsking: string;
    FPressed: TPoint;
    FAll: boolean;             // all are being looked up, sort them after that
    FChanged: boolean;
    function IsWaiting(Index: integer): boolean;
    function RowOf(Index: integer): string;
    procedure ShowRow(Index: integer);
    procedure FillList;
    procedure Sort;
    procedure Choose(Index: integer; Again: boolean);
    procedure Want(Index: integer; Again: boolean);
    procedure AskNext;
    procedure Answered(const Lookup: TLookup);
    procedure ShowResult;
    procedure ShowLeaks;
    procedure OpenPwned(Index: integer);
  public
    // Saved are earlier answers, as Save gave them.
    procedure Load(Addresses, Saved: TStrings);
    procedure Save(Saved: TStrings);
    // Something new was answered.
    property Changed: boolean read FChanged;
  end;

implementation

{$R *.lfm}

uses
  InkDraw, VaultStore, ListStyle;

procedure TfrmLeaks.FormCreate(Sender: TObject);
var
  Service: TLeakService;
  Head: string;
begin
  FQueue := TStringList.Create;
  FChosen := -1;
  mmoAddresses.AlternateColor := RowColor(1, False, False);
  mmoAddresses.HoverColor := HoverColor;
  mmoLeaks.AlternateColor := RowColor(1, False, False);
  mmoLeaks.HoverColor := HoverColor;
  mmoHead.StyleSheet := mmoAddresses.StyleSheet;
  Head := '<table><tr><td></td>';
  for Service in Services do
    Head := Head + '<td class="n dim">' + Service.Name + '</td>';
  mmoHead.AppendBlock(Head + '<td class="a"></td></tr></table>', itfHTML);
end;

procedure TfrmLeaks.FormDestroy(Sender: TObject);
begin
  if FThread <> nil then
    FThread.Forget;
  FQueue.Free;
end;

procedure TfrmLeaks.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
    Close;
end;

// The head stays above its columns when the list gets a scroll bar.
procedure TfrmLeaks.FormResize(Sender: TObject);
begin
  if mmoAddresses.ScrollBar.Visible then
    mmoHead.BorderSpacing.Right := mmoAddresses.ScrollBar.Width
  else
    mmoHead.BorderSpacing.Right := 0;
end;

// A filled memo is at its end, and the worst ones are at the top.
procedure TfrmLeaks.FormShow(Sender: TObject);
begin
  mmoAddresses.ScrollTo(0);
end;

procedure TfrmLeaks.Load(Addresses, Saved: TStrings);
var
  Old: TLookup;
  I, J: integer;
begin
  SetLength(FItems, Addresses.Count);
  for I := 0 to High(FItems) do
    FItems[I] := NewLookup(Addresses[I]);
  for J := 0 to Saved.Count - 1 do
  begin
    Old := TextToLookup(Saved[J]);
    for I := 0 to High(FItems) do
      if FItems[I].Address = Old.Address then
        FItems[I] := Old;
  end;
  Sort;
  FillList;
  ShowResult;
end;

procedure TfrmLeaks.Save(Saved: TStrings);
var
  Item: TLookup;
begin
  Saved.Clear;
  for Item in FItems do
    if LastAnswer(Item) <> '' then
      Saved.Add(LookupToText(Item));
end;

// The most leaks first, then those in none, then those never looked up. The
// same number stays in the order of the alphabet.
procedure TfrmLeaks.Sort;
var
  Item: TLookup;
  Counts: array of integer;
  Chosen: string;
  I, J, N: integer;
begin
  Chosen := '';
  if FChosen >= 0 then
    Chosen := FItems[FChosen].Address;
  SetLength(Counts, Length(FItems));
  for I := 0 to High(FItems) do
  begin
    Item := FItems[I];
    N := -1;
    if LastAnswer(Item) <> '' then
      N := Length(AllLeaks(Item));
    J := I;
    while (J > 0) and ((Counts[J - 1] < N) or ((Counts[J - 1] = N) and (FItems[J - 1].Address > Item.Address))) do
    begin
      Counts[J] := Counts[J - 1];
      FItems[J] := FItems[J - 1];
      Dec(J);
    end;
    Counts[J] := N;
    FItems[J] := Item;
  end;
  for I := 0 to High(FItems) do
    if FItems[I].Address = Chosen then
      FChosen := I;
end;

function TfrmLeaks.IsWaiting(Index: integer): boolean;
begin
  Result := (FItems[Index].Address = FAsking) or (FQueue.IndexOf(FItems[Index].Address) >= 0);
end;

function AgeOf(const Stamp: string): string;
var
  Days: integer;
begin
  Days := Trunc(LocalTimeToUniversal(Now) - StampToUtc(Stamp));
  if Days < 1 then
    Result := 'Looked up today'
  else if Days = 1 then
    Result := 'Looked up yesterday'
  else
    Result := Format('Looked up %d days ago', [Days]);
end;

// A long address goes on in the next line, after the @ or before a dot.
function Breakable(const Address: string): string;
begin
  Result := HTMLEscape(Address);
  Result := StringReplace(Result, '@', '@<wbr>', [rfReplaceAll]);
  Result := StringReplace(Result, '.', '<wbr>.', [rfReplaceAll]);
end;

function TfrmLeaks.RowOf(Index: integer): string;
var
  A: TAnswer;
  State, Last: string;
begin
  Last := LastAnswer(FItems[Index]);
  if FItems[Index].Address = FAsking then
    State := 'Asking...'
  else if IsWaiting(Index) then
    State := 'Waiting...'
  else if Last = '' then
    State := 'Click to look it up'
  else
    State := AgeOf(Last);
  Result := '<table><tr><td><span class="who">' + Breakable(FItems[Index].Address) + '</span><br><span class="dim">' + State + '</span></td>';
  for A in FItems[Index].Answers do
    if A.Problem <> '' then
      Result := Result + '<td class="n dim">no answer</td>'
    else if A.Asked = '' then
      Result := Result + '<td class="n dim">-</td>'
    else if A.Leaks = nil then
      Result := Result + '<td class="n">0</td>'
    else
      Result := Result + Format('<td class="n bad">%d</td>', [Length(A.Leaks)]);
  Result := Result + '<td class="a">';
  if (Last <> '') and not IsWaiting(Index) then
    Result := Result + '<a href="again">Look up again</a><br>';
  Result := Result + '<a href="pwned">haveibeenpwned</a></td></tr></table>';
end;

procedure TfrmLeaks.ShowRow(Index: integer);
var
  Band: TColor;
begin
  Band := clNone;
  if Index = FChosen then
    Band := HoverColor;
  mmoAddresses.ReplaceBlock(Index, RowOf(Index), itfHTML, Band);
end;

procedure TfrmLeaks.FillList;
var
  I: integer;
begin
  mmoAddresses.BeginUpdate;
  try
    while mmoAddresses.Count < Length(FItems) do
      mmoAddresses.AppendBlock('', itfHTML);
    for I := 0 to High(FItems) do
      ShowRow(I);
  finally
    mmoAddresses.EndUpdate;
  end;
  FormResize(nil);
end;

// Shows the leaks of an address, and looks it up when that was not done yet.
procedure TfrmLeaks.Choose(Index: integer; Again: boolean);
begin
  if (Index < 0) or (Index > High(FItems)) then
    Exit;
  if Index <> FChosen then
  begin
    FChosen := Index;
    ShowLeaks;
  end;
  Want(Index, Again);
  AskNext;
end;

procedure TfrmLeaks.mmoAddressesLinkClick(Sender: TObject; LineIndex: integer; const LinkName: string);
begin
  if LinkName = 'again' then
    Choose(LineIndex, True)
  else if LinkName = 'pwned' then
    OpenPwned(LineIndex);
end;

procedure TfrmLeaks.mmoAddressesMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
begin
  FPressed := Point(X, Y);
end;

// A click anywhere in the row. Dragging scrolls the list.
procedure TfrmLeaks.mmoAddressesMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
begin
  // a link does its own thing
  if (Button = mbLeft) and (mmoAddresses.HoverLink = '') and (Abs(X - FPressed.X) < 5) and (Abs(Y - FPressed.Y) < 5) then
    Choose(mmoAddresses.EntryAt(X, Y), False);
end;

procedure TfrmLeaks.btnAllClick(Sender: TObject);
var
  I: integer;
begin
  for I := 0 to High(FItems) do
    Want(I, False);
  FAll := FQueue.Count > 0;
  AskNext;
end;

procedure TfrmLeaks.Want(Index: integer; Again: boolean);
var
  A: TAnswer;
begin
  for A in FItems[Index].Answers do
    Again := Again or (A.Asked = '') or (A.Problem <> '');
  if Again and not IsWaiting(Index) then
    FQueue.Add(FItems[Index].Address);
end;

procedure TfrmLeaks.AskNext;
var
  I: integer;
begin
  if (FThread = nil) and (FQueue.Count > 0) then
  begin
    FAsking := FQueue[0];
    FQueue.Delete(0);
    for I := 0 to High(FItems) do
      if FItems[I].Address = FAsking then
        FThread := TLookupThread.Create(FItems[I], @Answered);
  end;
  FillList;
  ShowResult;
end;

procedure TfrmLeaks.Answered(const Lookup: TLookup);
var
  I: integer;
begin
  FThread := nil;
  FAsking := '';
  for I := 0 to High(FItems) do
    if FItems[I].Address = Lookup.Address then
    begin
      FChanged := FChanged or (LastAnswer(Lookup) <> LastAnswer(FItems[I]));
      FItems[I] := Lookup;
      if I = FChosen then
        ShowLeaks;
    end;
  // not after each single one, as the rows would move under the mouse
  if FAll and (FQueue.Count = 0) then
  begin
    FAll := False;
    Sort;
  end;
  AskNext;
end;

procedure TfrmLeaks.ShowResult;
var
  I, N: integer;
  S: string;
begin
  if FChosen < 0 then
  begin
    lblResult.Caption := 'Click an address to see its leaks.';
    Exit;
  end;
  S := '<b>' + HTMLEscape(FItems[FChosen].Address) + '</b>';
  N := Length(AllLeaks(FItems[FChosen]));
  if IsWaiting(FChosen) then
    S := S + ' is being looked up.'
  else if LastAnswer(FItems[FChosen]) = '' then
    S := S + ' was not looked up.'
  else if N = 0 then
    S := S + ' is in no leak known to the services that answered.'
  else if N = 1 then
    S := S + ' is in <b><font color="#CC2A2A">1</font></b> known leak.'
  else
    S := S + Format(' is in <b><font color="#CC2A2A">%d</font></b> known leaks.', [N]);
  for I := 0 to High(Services) do
    if FItems[FChosen].Answers[I].Problem <> '' then
      S := S + Format('<br>%s: %s.', [Services[I].Name, HTMLEscape(FItems[FChosen].Answers[I].Problem)]);
  lblResult.Caption := S;
end;

procedure TfrmLeaks.ShowLeaks;
var
  Leak: TLeak;
  S: string;
begin
  mmoLeaks.BeginUpdate;
  try
    mmoLeaks.Clear;
    for Leak in AllLeaks(FItems[FChosen]) do
    begin
      S := '<b>' + HTMLEscape(Leak.Name) + '</b> <span class="dim">' + HTMLEscape(Leak.Date) + '</span><br>';
      if Leak.Data = '' then
        S := S + '<span class="dim">Not known what got out</span>'
      else if Leak.Passwords then
        S := S + '<span class="bad">' + HTMLEscape(Leak.Data) + '</span>'
      else
        S := S + '<span class="dim">' + HTMLEscape(Leak.Data) + '</span>';
      mmoLeaks.AppendBlock('<div>' + S + '</div>', itfHTML);
    end;
  finally
    mmoLeaks.EndUpdate;
  end;
  mmoLeaks.ScrollTo(0);
end;

// Asking that one costs money, its web page does not.
procedure TfrmLeaks.OpenPwned(Index: integer);
var
  S: string;
begin
  S := StringReplace(FItems[Index].Address, '%', '%25', [rfReplaceAll]);
  OpenURL('https://haveibeenpwned.com/account/' + StringReplace(S, '+', '%2B', [rfReplaceAll]));
end;

// The Tag is the number of the service.
procedure TfrmLeaks.LinkClick(Sender: TObject);
begin
  OpenURL(Services[(Sender as TLabel).Tag].Site);
end;

end.
