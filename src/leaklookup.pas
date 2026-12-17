unit leaklookup;

{$mode ObjFPC}{$H+}

// Asks free services in which known leaks an email address turned up.
// XposedOrNot gets the address. LeakCheck gets a part of its hash.
// Another service is one more line in Services and a function that asks it.

interface

uses
  Classes, SysUtils;

type
  TLeak = record
    Name, Date: string;  // the year, or year and month
    Site: string;
    Data: string;        // what got out, when the service says so
    Passwords: boolean;
  end;

  TLeaks = array of TLeak;

  TAnswer = record
    Asked: string;       // when it answered, UTC, or ''
    Problem: string;     // why it did not the last time
    Leaks: TLeaks;
  end;

  TLookup = record
    Address: string;
    Answers: array of TAnswer;   // one for each service
  end;

  TLeakService = record
    Name, Site: string;
    Ask: function(const Address: string): TLeaks;
  end;

  TLookupEvent = procedure(const Lookup: TLookup) of object;

  { TLookupThread }

  TLookupThread = class(TThread)
  private
    FLookup: TLookup;
    FOnDone: TLookupEvent;
    procedure Report;
  protected
    procedure Execute; override;
  public
    // A service that does not answer keeps what it said before.
    constructor Create(const Before: TLookup; AOnDone: TLookupEvent);
    // Call from the main thread when the answer is not wanted any more.
    procedure Forget;
  end;

// These read an answer and put its leaks in Leaks, the newest first. They
// raise an exception when the answer is none.
procedure ReadXposedOrNot(const Answer: string; var Leaks: TLeaks);
procedure ReadLeakCheck(const Answer: string; var Leaks: TLeaks);
function AskXposedOrNot(const Address: string): TLeaks;
function AskLeakCheck(const Address: string): TLeaks;

const
  Services: array[0..1] of TLeakService = (
    (Name: 'XposedOrNot'; Site: 'https://xposedornot.com'; Ask: @AskXposedOrNot),
    (Name: 'LeakCheck'; Site: 'https://leakcheck.io'; Ask: @AskLeakCheck));

function NewLookup(const Address: string): TLookup;
// When the last answer came, UTC, or '' when there is none.
function LastAnswer(const Lookup: TLookup): string;
// The leaks of all services. One that several know is in it once.
function AllLeaks(const Lookup: TLookup): TLeaks;
// For keeping it. Reading gives an empty address when the text is no good.
function LookupToText(const Lookup: TLookup): string;
function TextToLookup(const Text: string): TLookup;

// What LeakCheck is asked with.
function LeakCheckKey(const Address: string): string;
function LooksLikeAddress(const S: string): boolean;

implementation

uses
  StrUtils, fphttpclient, opensslsockets, fpjson, jsonparser, VaultCrypt, VaultStore;

const
  // LeakCheck takes one question a second, XposedOrNot two
  Pause = 1200;

var
  LastAsked: QWord = 0;

function LooksLikeAddress(const S: string): boolean;
var
  At: integer;
begin
  At := Pos('@', S);
  Result := (At > 1) and (PosEx('.', S, At + 2) > 0) and (PosEx('@', S, At + 1) = 0) and (S[Length(S)] <> '.') and (PosSet([#0..' ', ',', ';', '/', '<', '>', '"'], S) = 0);
end;

function LeakCheckKey(const Address: string): string;
begin
  Result := Copy(LowerCase(Sha256Hex(BytesOf(LowerCase(Trim(Address))))), 1, 24);
end;

// The same leak is "Canva" here and "Canva.com" there.
function Plain(const Name: string): string;
var
  C: char;
  S: string;
  I: integer;
begin
  Result := '';
  S := LowerCase(Name);
  I := RPos('.', S);
  if (I > 1) and (Length(S) - I in [2..4]) and (PosSet([' ', '('], S) = 0) then
    SetLength(S, I - 1);
  for C in S do
    if C in ['a'..'z', '0'..'9', #128..#255] then
      Result := Result + C;
end;

function SameLeak(const A, B: TLeak): boolean;
begin
  // a site can have leaked more than once, so then the year counts too
  Result := (Plain(A.Name) = Plain(B.Name)) or ((Copy(A.Date, 1, 4) = Copy(B.Date, 1, 4)) and (((A.Site <> '') and (Plain(A.Site) = Plain(B.Name))) or
    ((B.Site <> '') and (Plain(B.Site) = Plain(A.Name)))));
end;

procedure Put(var Leaks: TLeaks; Leak: TLeak);
var
  I: integer;
begin
  for I := 0 to High(Leaks) do
    if SameLeak(Leaks[I], Leak) then
    begin
      // "2019-05" says more than "2019"
      if (Length(Leak.Date) < Length(Leaks[I].Date)) or not StartsStr(Leaks[I].Date, Leak.Date) then
        Leak.Date := Leaks[I].Date;
      if Leaks[I].Data <> '' then
      begin
        Leak.Name := Leaks[I].Name;
        Leak.Site := Leaks[I].Site;
        Leak.Data := Leaks[I].Data;
        Leak.Passwords := Leaks[I].Passwords;
      end;
      Delete(Leaks, I, 1);
      Break;
    end;
  I := Length(Leaks);
  while (I > 0) and (Leaks[I - 1].Date < Leak.Date) do
    Dec(I);
  Insert(Leak, Leaks, I);
end;

function AsObject(const Answer: string): TJSONObject;
var
  Data: TJSONData;
begin
  Data := GetJSON(Answer);
  if Data is TJSONObject then
    Exit(TJSONObject(Data));
  Data.Free;
  raise Exception.Create('an answer that makes no sense');
end;

procedure ReadXposedOrNot(const Answer: string; var Leaks: TLeaks);
var
  Data: TJSONObject;
  Found, List: TJSONData;
  Item: TJSONObject;
  Leak: TLeak;
  Kinds: string;
  I: integer;
begin
  Data := AsObject(Answer);
  try
    Found := Data.Find('ExposedBreaches');
    if (Found = nil) and (Data.Find('Error') = nil) then
      raise Exception.Create('an answer that makes no sense');
    // nothing found is a null here
    if not (Found is TJSONObject) then
      Exit;
    List := TJSONObject(Found).Find('breaches_details');
    if not (List is TJSONArray) then
      raise Exception.Create('an answer that makes no sense');
    for I := 0 to List.Count - 1 do
    begin
      Item := TJSONArray(List).Objects[I];
      Leak.Name := Item.Get('breach', '');
      Leak.Date := Item.Get('xposed_date', '');
      Kinds := Item.Get('xposed_data', '');
      Leak.Data := string.Join(', ', Kinds.Split([';'], TStringSplitOptions.ExcludeEmpty));
      Leak.Passwords := Pos('password', LowerCase(Leak.Data)) > 0;
      Leak.Site := Item.Get('domain', '');
      Put(Leaks, Leak);
    end;
  finally
    Data.Free;
  end;
end;

procedure ReadLeakCheck(const Answer: string; var Leaks: TLeaks);
var
  Data: TJSONObject;
  List: TJSONData;
  Item: TJSONObject;
  Leak: TLeak;
  I: integer;
begin
  Data := AsObject(Answer);
  try
    if not Data.Get('success', False) then
    begin
      if SameText(Data.Get('error', ''), 'Not found') then
        Exit;
      raise Exception.Create(Data.Get('error', 'an answer that makes no sense'));
    end;
    List := Data.Find('sources');
    if not (List is TJSONArray) then
      raise Exception.Create('an answer that makes no sense');
    for I := 0 to List.Count - 1 do
    begin
      Item := TJSONArray(List).Objects[I];
      Leak := Default(TLeak);
      Leak.Name := Item.Get('name', '');
      Leak.Date := Item.Get('date', '');
      Put(Leaks, Leak);
    end;
  finally
    Data.Free;
  end;
end;

// The certificate is checked, so nobody between reads the address.
function Ask(const URL: string): string;
var
  Client: TFPHTTPClient;
  Body: TStringStream;
begin
  Client := TFPHTTPClient.Create(nil);
  Body := TStringStream.Create('');
  try
    Client.VerifySSLCertificate := True;
    Client.ConnectTimeout := 10000;
    Client.IOTimeout := 15000;
    Client.HTTPMethod('GET', URL, Body, [200, 404, 429]);
    if Client.ResponseStatusCode = 429 then
      raise Exception.Create('enough questions for now, try again later');
    Result := Body.DataString;
  finally
    Body.Free;
    Client.Free;
  end;
end;

function AskXposedOrNot(const Address: string): TLeaks;
begin
  Result := nil;
  ReadXposedOrNot(Ask('https://api.xposedornot.com/v1/breach-analytics?email=' + EncodeURLElement(Address)), Result);
end;

function AskLeakCheck(const Address: string): TLeaks;
begin
  Result := nil;
  ReadLeakCheck(Ask('https://leakcheck.io/api/public?check=' + LeakCheckKey(Address)), Result);
end;

function NewLookup(const Address: string): TLookup;
begin
  Result := Default(TLookup);
  Result.Address := Address;
  SetLength(Result.Answers, Length(Services));
end;

function LastAnswer(const Lookup: TLookup): string;
var
  A: TAnswer;
begin
  Result := '';
  for A in Lookup.Answers do
    if A.Asked > Result then
      Result := A.Asked;
end;

function AllLeaks(const Lookup: TLookup): TLeaks;
var
  A: TAnswer;
  Leak: TLeak;
begin
  Result := nil;
  for A in Lookup.Answers do
    for Leak in A.Leaks do
      Put(Result, Leak);
end;

function LookupToText(const Lookup: TLookup): string;
var
  Root, All, One: TJSONObject;
  List: TJSONArray;
  Leak: TLeak;
  I: integer;
begin
  Root := TJSONObject.Create(['address', Lookup.Address]);
  try
    All := TJSONObject.Create;
    Root.Add('answers', All);
    for I := 0 to High(Lookup.Answers) do
      if Lookup.Answers[I].Asked <> '' then
      begin
        List := TJSONArray.Create;
        One := TJSONObject.Create(['asked', Lookup.Answers[I].Asked, 'leaks', List]);
        All.Add(Services[I].Name, One);
        for Leak in Lookup.Answers[I].Leaks do
          List.Add(TJSONObject.Create(['name', Leak.Name, 'date', Leak.Date, 'site', Leak.Site, 'data', Leak.Data, 'passwords', Leak.Passwords]));
      end;
    Result := Root.AsJSON;
  finally
    Root.Free;
  end;
end;

function TextToLookup(const Text: string): TLookup;
var
  Root, All, One: TJSONObject;
  List: TJSONArray;
  I, J: integer;
begin
  Result := NewLookup('');
  Root := nil;
  try
    try
      Root := AsObject(Text);
      All := Root.Objects['answers'];
      for I := 0 to High(Services) do
        if All.IndexOfName(Services[I].Name) >= 0 then
        begin
          One := All.Objects[Services[I].Name];
          Result.Answers[I].Asked := One.Strings['asked'];
          List := One.Arrays['leaks'];
          SetLength(Result.Answers[I].Leaks, List.Count);
          for J := 0 to List.Count - 1 do
            with Result.Answers[I].Leaks[J] do
            begin
              Name := List.Objects[J].Get('name', '');
              Date := List.Objects[J].Get('date', '');
              Site := List.Objects[J].Get('site', '');
              Data := List.Objects[J].Get('data', '');
              Passwords := List.Objects[J].Get('passwords', False);
            end;
        end;
      Result.Address := Root.Strings['address'];
    except
      // it can be asked again
      Result := NewLookup('');
    end;
  finally
    Root.Free;
  end;
end;

{ TLookupThread }

constructor TLookupThread.Create(const Before: TLookup; AOnDone: TLookupEvent);
begin
  FLookup := Before;
  // its own copy, as the window goes on reading the other one
  SetLength(FLookup.Answers, Length(FLookup.Answers));
  FOnDone := AOnDone;
  FreeOnTerminate := True;
  inherited Create(False);
end;

procedure TLookupThread.Forget;
begin
  FOnDone := nil;
  Terminate;
end;

procedure TLookupThread.Report;
begin
  if FOnDone <> nil then
    FOnDone(FLookup);
end;

procedure TLookupThread.Execute;
var
  I: integer;
begin
  while not Terminated and (GetTickCount64 - LastAsked < Pause) do
    Sleep(50);
  LastAsked := GetTickCount64;
  for I := 0 to High(Services) do
    if not Terminated then
    try
      FLookup.Answers[I].Problem := '';
      FLookup.Answers[I].Leaks := Services[I].Ask(FLookup.Address);
      FLookup.Answers[I].Asked := UtcStamp;
    except
      on E: Exception do
        FLookup.Answers[I].Problem := E.Message;
    end;
  Synchronize(@Report);
end;

end.
