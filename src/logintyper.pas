unit LoginTyper;

{$mode ObjFPC}{$H+}

// Types into a box of another program. The window and the box are looked at
// again before every character, so nothing goes anywhere else.

interface

uses
  Classes, SysUtils, WindowManagerIntf, LoginWatch;

type
  TTypingCheck = function: boolean of object;
  TTypingStopped = procedure(const Why: string) of object;

  { TLoginTyper }

  TLoginTyper = class
  private
    FWindow: TWindowHandle;
    FForm: TLoginForm;         // the form of a page being typed into, if known
    FBox: TLoginBox;           // and its box with the focus
    FTyped: integer;
    FPaced: boolean;           // the box tells how much has arrived
    FMayType: TTypingCheck;
    FOnTyping: TNotifyEvent;
    FOnStopped: TTypingStopped;
    procedure BeforeChar(Sender: TObject; var Go: boolean);
  public
    // Where the caret is, while this is the window in front.
    procedure TypeText(const Text: string; Window: TWindowHandle);
    // For a box the watch has found: what was in it is replaced.
    procedure FillField(const Field: TLoginField; Window: TWindowHandle; const Value: string);
    // Into a box of the form that Field is in, and only if it has the focus.
    // Arrived is how many characters are in it then, or -1.
    function FillBox(const Field: TLoginField; Window: TWindowHandle; Form: TLoginForm; const Box: TLoginBox; const Value: string; out Arrived: integer): boolean;
    // Asked before every character.
    property MayType: TTypingCheck read FMayType write FMayType;
    property OnTyping: TNotifyEvent read FOnTyping write FOnTyping;
    property OnStopped: TTypingStopped read FOnStopped write FOnStopped;
  end;

// The window in front, or 0 when it is not known.
function WindowNow: TWindowHandle;

implementation

uses
  LCLType, LazUTF8, HIDMouseAndKeyInput, WindowManager{$IFDEF DARWIN}, BrowserPopup{$ENDIF};

const
  TypingGap = 25;  // ms between two characters

function WindowNow: TWindowHandle;
begin
  Result := 0;
  if WindowMgr <> nil then
    Result := WindowMgr.GetActiveWindow;
end;

procedure TLoginTyper.TypeText(const Text: string; Window: TWindowHandle);
begin
  FOnTyping(Self);
  if Text = '' then
    Exit;
  FWindow := Window;
  KeyInput.OnBeforeChar := @BeforeChar;
  // a touch slower than at once: an input method such as IBus can lose or
  // swap keys that come too fast, and a long password is still quickly done
  KeyInput.PressString(Text, TypingGap);
end;

// The rest of a password does not go into a window that came up meanwhile, nor
// into another box the page put the focus in. As a page may do that on any
// character, each one has to arrive before the next is typed.
procedure TLoginTyper.BeforeChar(Sender: TObject; var Go: boolean);
begin
  Go := False;
  if not FMayType() then
    Exit;
  Go := WindowNow = FWindow;
  if not Go then
    FOnStopped('Another window came up, so the typing was stopped. Click the box and try again.');
  if not Go or (FForm = nil) then
    Exit;
  if FPaced and (FTyped > 0) then
    FPaced := FForm.WaitForText(FBox, FTyped) = FTyped;
  Go := FForm.HasFocus(FBox);
  if Go then
    Inc(FTyped)
  else
    FOnStopped('The page moved on to another box, so the typing was stopped.');
end;

procedure TLoginTyper.FillField(const Field: TLoginField; Window: TWindowHandle; const Value: string);
begin
  if Value = '' then
    Exit;
  {$IFDEF DARWIN}
  // a click into Agneta's list brought Agneta in front
  BringBack(Field.ProcessID);
  {$ENDIF}
  if WindowNow <> Window then
    Exit;
  {$IFDEF DARWIN}
  if not HasFocus(Field.Box) and not HasFocus(LastFocused) then
    Exit;
  LastFocused := Default(TLoginBox);
  // Command-A
  KeyInput.Down(VK_LWIN);
  KeyInput.Press(VK_A);
  KeyInput.Up(VK_LWIN);
  {$ELSE}
  KeyInput.Apply([ssCtrl]);
  KeyInput.Press(VK_A);
  KeyInput.Unapply([ssCtrl]);
  {$ENDIF}
  TypeText(Value, Window);
end;

function TLoginTyper.FillBox(const Field: TLoginField; Window: TWindowHandle; Form: TLoginForm; const Box: TLoginBox; const Value: string; out Arrived: integer): boolean;
begin
  Arrived := -1;
  Result := (WindowNow = Window) and Form.Focus(Box);
  if not Result or (Value = '') then
    Exit;
  FForm := Form;
  FBox := Box;
  FTyped := 0;
  FPaced := True;
  try
    FillField(Field, Window, Value);
  finally
    FForm := nil;
  end;
  Arrived := Form.WaitForText(Box, UTF8Length(Value));
end;

end.
