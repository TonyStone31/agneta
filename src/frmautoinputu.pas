unit frmautoinputu;

{$mode ObjFPC}{$H+}

// The assistant: a small window beside the one that asks for a login. Only the
// logins used there before are listed, with a line for all the others; a
// search looks through all. User name and password are dragged into its
// boxes, or typed by a hotkey; a double-click types the password.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, LCLType, ExtCtrls, Buttons, StdCtrls, Menus, Types,
  InkEdit, CrossDragDropHelpers, VaultStore;

type

  { TfrmAutoInput }

  TfrmAutoInput = class(TForm)
    btnClose: TButton;
    btnDragPass: TBitBtn;
    btnDragUser: TBitBtn;
    btnRevealPass: TSpeedButton;
    dragPass: TCrossDragDropSource;
    dragUser: TCrossDragDropSource;
    edtPass: TInkEdit;
    edtSearch: TEdit;
    edtUser: TEdit;
    lblPassword: TLabel;
    lblUsername: TLabel;
    lblWindow: TLabel;
    lstLogins: TListBox;
    mnuLogin: TPopupMenu;
    mnuOpenEntry: TMenuItem;
    pnlMain: TPanel;
    tmrIdle: TIdleTimer;
    tmrReveal: TTimer;
    procedure btnRevealPassClick(Sender: TObject);
    procedure dragBegin(Sender: TObject);
    procedure dragEnd(Sender: TObject; Outcome: TCrossDragDropOutcome);
    procedure dragPassGetText(Sender: TObject; out AText: string);
    procedure dragUserGetText(Sender: TObject; out AText: string);
    procedure lstLoginsContextPopup(Sender: TObject; MousePos: TPoint; var Handled: boolean);
    procedure lstLoginsDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
    procedure lstLoginsDblClick(Sender: TObject);
    procedure ChooseKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure lstLoginsSelectionChange(Sender: TObject; User: boolean);
    procedure mnuOpenEntryClick(Sender: TObject);
    procedure FillList(Sender: TObject);
    procedure HidePassword(Sender: TObject);
    // Takes everything secret off the window and hides it.
    procedure Clear(Sender: TObject);
  private
    FFullSize: TPoint;        // while a drag has the window shrunk
    FFirst: TStringArray;     // the logins that fit the window
    FShown: TStringArray;     // the ID of each line, '' for the one that shows all
    FAll: boolean;            // all logins listed, not only those used here
    FChoosing: boolean;       // the password is on its way
    procedure Choose;
    procedure TypeChosen(Data: PtrInt);
    procedure PlaceBeside(const Target: TRect);
  public
    // First holds the IDs of the logins to put on top.
    procedure ShowFor(const WindowTitle: string; const Target: TRect; const First: TStringArray);
    function SelectedEntry: TVaultEntry;
  end;

var
  frmAutoInput: TfrmAutoInput;

implementation

uses
  Math, StrUtils, ListStyle, frmmainu;

  {$R *.lfm}

procedure TfrmAutoInput.ShowFor(const WindowTitle: string; const Target: TRect; const First: TStringArray);
begin
  FFirst := First;
  lblWindow.Caption := 'Login for: ' + WindowTitle;
  HidePassword(nil);
  FAll := First = nil;
  edtSearch.Text := '';
  FillList(nil);
  PlaceBeside(Target);
  Show;
end;

procedure TfrmAutoInput.Clear(Sender: TObject);
begin
  Hide;
  HidePassword(nil);
  lstLogins.Clear;
  FShown := nil;
  FFirst := nil;
  edtSearch.Text := '';
  edtUser.Text := '';
  edtPass.Text := '';
end;

// On the right of the window if there is room, and always on its monitor.
procedure TfrmAutoInput.PlaceBeside(const Target: TRect);
var
  Area: TRect;
begin
  if Target.IsEmpty then
    Area := Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect
  else
    Area := Screen.MonitorFromRect(Target).WorkareaRect;
  Left := EnsureRange(Target.Right, Area.Left, Max(Area.Left, Area.Right - Width));
  Top := EnsureRange(Target.Top, Area.Top, Max(Area.Top, Area.Bottom - Height));
end;

procedure TfrmAutoInput.FillList(Sender: TObject);
var
  Entry: TVaultEntry;
  Find, ID, Line: string;
  Names: TStringList;
  I: integer;

  function Fits(E: TVaultEntry): boolean;
  begin
    Result := (E.Deleted = '') and (E.Kind = ekLogin) and ((Find = '') or (Pos(Find, LowerCase(E[efName])) > 0) or
      (Pos(Find, LowerCase(E[efUsername])) > 0) or (Pos(Find, LowerCase(E[efURL])) > 0));
  end;

begin
  Find := LowerCase(Trim(edtSearch.Text));
  FShown := nil;
  Names := TStringList.Create;
  lstLogins.Items.BeginUpdate;
  try
    lstLogins.Clear;
    for ID in FFirst do
    begin
      Entry := frmMain.Vault.Find(ID);
      if (Entry <> nil) and Fits(Entry) then
        Names.AddObject(Entry.Title, Entry);
    end;
    // the others only when wanted
    for Entry in frmMain.Vault.Entries do
      if (FAll or (Find <> '')) and Fits(Entry) and not MatchStr(Entry.ID, FFirst) then
      begin
        Line := Entry.Title;
        // sorted below the ones that fit
        I := Names.Count;
        while (I > 0) and not MatchStr(TVaultEntry(Names.Objects[I - 1]).ID, FFirst) and (AnsiCompareText(Line, Names[I - 1]) < 0) do
          Dec(I);
        Names.InsertObject(I, Line, Entry);
      end;
    for I := 0 to Names.Count - 1 do
    begin
      Entry := TVaultEntry(Names.Objects[I]);
      Insert(Entry.ID, FShown, I);
      lstLogins.Items.Add(Names[I]);
    end;
    if not FAll and (Find = '') then
    begin
      Insert('', FShown, Length(FShown));
      lstLogins.Items.Add('Show all logins...');
    end;
  finally
    lstLogins.Items.EndUpdate;
    Names.Free;
  end;
  // without a search the first one is chosen only when it fits the window
  if (lstLogins.Count > 0) and (FShown[0] <> '') and ((Find <> '') or MatchStr(FShown[0], FFirst)) then
    lstLogins.ItemIndex := 0;
  lstLoginsSelectionChange(nil, False);
end;

// The same two lines as in the main window.
procedure TfrmAutoInput.lstLoginsDrawItem(Control: TWinControl; Index: integer; ARect: TRect; State: TOwnerDrawState);
var
  Entry: TVaultEntry;
  X, Middle, H: integer;
begin
  if (Index < 0) or (Index > High(FShown)) then
    Exit;
  with lstLogins.Canvas do
  begin
    Brush.Style := bsSolid;
    Brush.Color := RowColor(Index, odSelected in State, False);
    FillRect(ARect);
    Brush.Style := bsClear;
    X := ARect.Left + Scale96ToForm(8);
    Middle := (ARect.Top + ARect.Bottom) div 2;
    Font.Assign(lstLogins.Font);
    Font.Color := clWindowText;
    Font.Style := [fsBold];
    H := TextHeight('Hg');
    if FShown[Index] = '' then
    begin
      Font.Style := [];
      Font.Color := clGrayText;
      TextRect(ARect, X, Middle - H div 2, lstLogins.Items[Index]);
      Exit;
    end;
    Entry := frmMain.Vault.Find(FShown[Index]);
    if (Entry = nil) or (Entry[efUsername] = '') then
      TextRect(ARect, X, Middle - H div 2, lstLogins.Items[Index])
    else
    begin
      TextRect(ARect, X, Middle - H, lstLogins.Items[Index]);
      Font.Style := [];
      Font.Color := clGrayText;
      TextRect(ARect, X, Middle + 1, Entry[efUsername]);
    end;
  end;
end;

function TfrmAutoInput.SelectedEntry: TVaultEntry;
begin
  Result := nil;
  if (lstLogins.ItemIndex >= 0) and (lstLogins.ItemIndex <= High(FShown)) and (FShown[lstLogins.ItemIndex] <> '') then
    Result := frmMain.Vault.Find(FShown[lstLogins.ItemIndex]);
end;

procedure TfrmAutoInput.lstLoginsSelectionChange(Sender: TObject; User: boolean);
var
  Entry: TVaultEntry;
begin
  // the line for all the others
  if (lstLogins.ItemIndex >= 0) and (lstLogins.ItemIndex <= High(FShown)) and (FShown[lstLogins.ItemIndex] = '') then
  begin
    FAll := True;
    FillList(nil);
    Exit;
  end;
  Entry := SelectedEntry;
  btnDragUser.Enabled := Entry <> nil;
  btnDragPass.Enabled := Entry <> nil;
  if Entry = nil then
  begin
    edtUser.Text := '';
    edtPass.Text := '';
  end
  else
  begin
    edtUser.Text := Entry[efUsername];
    edtPass.Text := Entry[efPassword];
  end;
end;

procedure TfrmAutoInput.lstLoginsDblClick(Sender: TObject);
begin
  Choose;
end;

procedure TfrmAutoInput.ChooseKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (Shift = []) then
  begin
    Key := 0;
    Choose;
  end;
end;

// The password goes into the window the assistant is for, once the click or
// the key is done with the list.
procedure TfrmAutoInput.Choose;
begin
  // a double-click can come as two
  if FChoosing or (SelectedEntry = nil) then
    Exit;
  FChoosing := True;
  Application.QueueAsyncCall(@TypeChosen, 0);
end;

procedure TfrmAutoInput.TypeChosen(Data: PtrInt);
begin
  try
    if Visible and (SelectedEntry <> nil) then
      frmMain.TypeChosen(SelectedEntry);
  finally
    FChoosing := False;
  end;
end;

procedure TfrmAutoInput.lstLoginsContextPopup(Sender: TObject; MousePos: TPoint; var Handled: boolean);
var
  I: integer;
begin
  I := lstLogins.ItemAtPos(MousePos, True);
  if I >= 0 then
    lstLogins.ItemIndex := I;
  Handled := SelectedEntry = nil;
end;

procedure TfrmAutoInput.mnuOpenEntryClick(Sender: TObject);
var
  Entry: TVaultEntry;
begin
  Entry := SelectedEntry;
  if Entry = nil then
    Exit;
  Hide;
  frmMain.NavigateTo(Entry);
end;

procedure TfrmAutoInput.btnRevealPassClick(Sender: TObject);
begin
  if edtPass.PasswordChar = #0 then
    HidePassword(nil)
  else
  begin
    edtPass.PasswordChar := #0;
    tmrReveal.Enabled := True;
  end;
end;

procedure TfrmAutoInput.HidePassword(Sender: TObject);
begin
  tmrReveal.Enabled := False;
  edtPass.PasswordChar := '*';
end;

// While a user name or password is dragged, the window shrinks out of the way
// of the boxes behind it.
procedure TfrmAutoInput.dragBegin(Sender: TObject);
begin
  FFullSize := Point(Width, Height);
  pnlMain.Visible := False;
  SetBounds(Left, Top, 80, 80);
end;

procedure TfrmAutoInput.dragEnd(Sender: TObject; Outcome: TCrossDragDropOutcome);
begin
  SetBounds(Left, Top, FFullSize.X, FFullSize.Y);
  pnlMain.Visible := True;
  if (Outcome = cdoDropped) and (SelectedEntry <> nil) then
    frmMain.RememberProgram(SelectedEntry);
end;

procedure TfrmAutoInput.dragUserGetText(Sender: TObject; out AText: string);
begin
  AText := edtUser.Text;
end;

procedure TfrmAutoInput.dragPassGetText(Sender: TObject; out AText: string);
begin
  AText := edtPass.Text;
end;

end.
