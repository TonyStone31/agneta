library agnetavault;

{$mode ObjFPC}{$H+}

// The vault code of the desktop for the phone app. Vault.kt has the other
// side; it lets one thread in at a time.

uses
  ClpIIesEngine, // first, as another unit spells it in a way Linux does not find
  Classes,
  SysUtils,
  fpjson,
  jsonparser,
  jni,
  VaultCrypt,
  VaultStore,
  OneTimeCode,
  PayCards,
  RecoveryWords,
  PasswordAudit,
  QRRead,
  LastPassImport,
  LastPassNotes,
  CoreProcs,
  QuantumKeys,
  SiteMatch,
  Passkeys,
  FidoKeys,
  FidoNfc,
  KeyVault;

  function FromJava(Env: PJNIEnv; A: jbyteArray): TBytes;
  begin
    Result := nil;
    SetLength(Result, Env^^.GetArrayLength(Env, A));
    if Length(Result) > 0 then
      Env^^.GetByteArrayRegion(Env, A, 0, Length(Result), @Result[0]);
  end;

  function ToJava(Env: PJNIEnv; const B: TBytes): jbyteArray;
  begin
    Result := Env^^.NewByteArray(Env, Length(B));
    if (Result <> nil) and (Length(B) > 0) then
      Env^^.SetByteArrayRegion(Env, Result, 0, Length(B), @B[0]);
  end;

  procedure Wipe(var B: TBytes);
  begin
    if Length(B) > 0 then
      FillChar(B[0], Length(B), 0);
  end;

  // The message reaches Kotlin as a VaultException, a wrong password or key as
  // a WrongKeyException.
  procedure Fail(Env: PJNIEnv; E: Exception);
  var
    Kind: jclass;
    Text: string;
  begin
    Text := E.Message;
    if E is EOutOfMemory then
      Text := 'The phone does not have enough free memory for this right now. Close other apps and try again.';
    if E is EVaultLocked then
      Kind := Env^^.FindClass(Env, 'us/tonystone/agneta/WrongKeyException')
    else
      Kind := Env^^.FindClass(Env, 'us/tonystone/agneta/VaultException');
    if Kind <> nil then
      Env^^.ThrowNew(Env, Kind, PChar(Text));
  end;

  // The key to the entries, for what the phone keeps behind the finger.
  function KeyWithSecret(Env: PJNIEnv; This: jobject; AFile, AnID, ASecret: jbyteArray): jbyteArray; cdecl;
  var
    ID, Secret: TBytes;
    Lock: TVaultLock;
    I, Own: integer;
  begin
    Result := nil;
    Lock := Default(TVaultLock);
    Secret := nil;
    try
      try
        ID := FromJava(Env, AnID);
        Secret := FromJava(Env, ASecret);
        Lock := ReadLock(FromJava(Env, AFile));
        Own := -1;
        for I := 0 to High(Lock.Keys) do
          if (Lock.Keys[I].Kind = kkPhone) and SameBytes(Lock.Keys[I].Credential, ID) then
            Own := I;
        if Own < 0 then
          raise EVaultLocked.Create('These passwords came before the phone was paired again. Let the computer send them once more, or use the master password.');
        UnlockWithKey(Lock, Own, Secret);
        Result := ToJava(Env, Lock.DataKey);
      finally
        Wipe(Secret);
        Wipe(Lock.DataKey);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  function KeyWithPassword(Env: PJNIEnv; This: jobject; AFile, APassword: jbyteArray): jbyteArray; cdecl;
  var
    Password: TBytes;
    Lock: TVaultLock;
  begin
    Result := nil;
    Lock := Default(TVaultLock);
    Password := nil;
    try
      try
        Password := FromJava(Env, APassword);
        Lock := ReadLock(FromJava(Env, AFile));
        UnlockWithPassword(Lock, BytesToText(Password));
        Result := ToJava(Env, Lock.DataKey);
      finally
        Wipe(Password);
        Wipe(Lock.DataKey);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The entries as JSON.
  function Open(Env: PJNIEnv; This: jobject; AFile, AKey: jbyteArray): jbyteArray; cdecl;
  var
    Data, Plain: TBytes;
    Lock: TVaultLock;
  begin
    Result := nil;
    Lock := Default(TVaultLock);
    Plain := nil;
    try
      try
        Data := FromJava(Env, AFile);
        Lock := ReadLock(Data);
        Lock.DataKey := FromJava(Env, AKey);
        Plain := OpenVault(Data, Lock);
        Result := ToJava(Env, Plain);
      finally
        Wipe(Plain);
        Wipe(Lock.DataKey);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The file with one entry changed; TVault.ApplyChange says what Json has.
  function Changed(Env: PJNIEnv; This: jobject; AFile, AKey, Json: jbyteArray): jbyteArray; cdecl;
  var
    Data, Text: TBytes;
    Lock: TVaultLock;
    Vault: TVault;
  begin
    Result := nil;
    Lock := Default(TVaultLock);
    Text := nil;
    Vault := TVault.Create('');
    try
      try
        Data := FromJava(Env, AFile);
        Text := FromJava(Env, Json);
        Lock.DataKey := FromJava(Env, AKey);
        Vault.Lock := Lock;
        Vault.TakeSealed(Data, '');
        Vault.ApplyChange(BytesToText(Text));
        Result := ToJava(Env, Vault.Sealed);
      finally
        Vault.WipeKey;
        Vault.Free;
        Wipe(Text);
        Wipe(Lock.DataKey);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The file with a way in for one more computer: its ID and secret, which
  // seal the key that is given, as the master password would.
  function WithComputer(Env: PJNIEnv; This: jobject; AFile, AKey, AnID, ASecret: jbyteArray): jbyteArray; cdecl;
  var
    Data, Secret: TBytes;
    Lock: TVaultLock;
    Vault: TVault;
  begin
    Result := nil;
    Lock := Default(TVaultLock);
    Secret := nil;
    Vault := TVault.Create('');
    try
      try
        Data := FromJava(Env, AFile);
        Secret := FromJava(Env, ASecret);
        Lock.DataKey := FromJava(Env, AKey);
        Vault.Lock := Lock;
        // raises when the key is not the one of this file
        Vault.TakeSealed(Data, '');
        Lock := Vault.Lock;
        AddSecurityKey(Lock, FromJava(Env, AnID), Secret, kkPhone);
        Vault.Lock := Lock;
        Result := ToJava(Env, Vault.Sealed);
      finally
        Vault.WipeKey;
        Vault.Free;
        Wipe(Secret);
        Wipe(Lock.DataKey);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The file of an attachment, sealed as on the computer with a key of its own.
  function SealFile(Env: PJNIEnv; This: jobject; AData, AKey, AnID: jbyteArray): jbyteArray; cdecl;
  var
    Data, Key: TBytes;
  begin
    Result := nil;
    Data := nil;
    Key := nil;
    try
      try
        Data := FromJava(Env, AData);
        Key := FromJava(Env, AKey);
        Result := ToJava(Env, SealBlob(Data, Key, BytesToText(FromJava(Env, AnID))));
      finally
        Wipe(Data);
        Wipe(Key);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // What is in it; raises when it is damaged or another one.
  function OpenFile(Env: PJNIEnv; This: jobject; ABlob, AKey, AnID: jbyteArray): jbyteArray; cdecl;
  var
    Plain, Key: TBytes;
  begin
    Result := nil;
    Plain := nil;
    Key := nil;
    try
      try
        Key := FromJava(Env, AKey);
        Plain := OpenBlob(FromJava(Env, ABlob), Key, BytesToText(FromJava(Env, AnID)));
        Result := ToJava(Env, Plain);
      finally
        Wipe(Plain);
        Wipe(Key);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The vault in a file that is opened with the key. WipeKey comes before Free.
  function VaultIn(const Data, Key: TBytes): TVault;
  var
    Lock: TVaultLock;
  begin
    Lock := Default(TVaultLock);
    Lock.DataKey := Key;
    Result := TVault.Create('');
    try
      Result.Lock := Lock;
      // raises when the key is not the one of this file
      Result.TakeSealed(Data, '');
    except
      Result.Free;
      raise;
    end;
  end;

  // A vault with nothing in it: its key, 32 bytes, and the file.
  function NewVault(Env: PJNIEnv; This: jobject; APassword: jbyteArray): jbyteArray; cdecl;
  var
    Password, Both: TBytes;
    Vault: TVault;
  begin
    Result := nil;
    Password := nil;
    Both := nil;
    Vault := TVault.Create('');
    try
      try
        Password := FromJava(Env, APassword);
        Vault.Password := BytesToText(Password);
        Vault.Revision := 1;
        Both := Concat(Vault.Lock.DataKey, Vault.Sealed);
        Result := ToJava(Env, Both);
      finally
        Wipe(Password);
        Wipe(Both);
        Vault.WipeKey;
        Vault.Free;
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The same vault under a new master password and a new key, again the key
  // and the file. No computer, finger or recovery words open it then.
  function WithMaster(Env: PJNIEnv; This: jobject; AFile, AKey, APassword: jbyteArray): jbyteArray; cdecl;
  var
    Key, Password, Both: TBytes;
    Lock: TVaultLock;
    Vault: TVault;
    HadWords: boolean;
  begin
    Result := nil;
    Key := nil;
    Password := nil;
    Both := nil;
    Vault := nil;
    try
      try
        Key := FromJava(Env, AKey);
        Password := FromJava(Env, APassword);
        Vault := VaultIn(FromJava(Env, AFile), Key);
        HadWords := RecoveryKeyIndex(Vault.Lock) >= 0;
        Vault.Password := BytesToText(Password);
        // else a computer brings the old ones back when it merges
        if HadWords then
        begin
          Lock := Vault.Lock;
          RemoveRecoveryWords(Lock);
          Vault.Lock := Lock;
        end;
        Inc(Vault.Revision);
        Both := Concat(Vault.Lock.DataKey, Vault.Sealed);
        Result := ToJava(Env, Both);
      finally
        Wipe(Key);
        Wipe(Password);
        Wipe(Both);
        if Vault <> nil then
          Vault.WipeKey;
        Vault.Free;
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The file with the recovery words of this entropy, or without any for nil.
  function WithWords(Env: PJNIEnv; This: jobject; AFile, AKey, AnEntropy: jbyteArray): jbyteArray; cdecl;
  var
    Key, Entropy: TBytes;
    Lock: TVaultLock;
    Vault: TVault;
  begin
    Result := nil;
    Key := nil;
    Entropy := nil;
    Vault := nil;
    try
      try
        Key := FromJava(Env, AKey);
        Vault := VaultIn(FromJava(Env, AFile), Key);
        Lock := Vault.Lock;
        if AnEntropy = nil then
          RemoveRecoveryWords(Lock)
        else
        begin
          Entropy := FromJava(Env, AnEntropy);
          SetRecoveryWords(Lock, Entropy);
        end;
        Vault.Lock := Lock;
        Inc(Vault.Revision);
        Result := ToJava(Env, Vault.Sealed);
      finally
        Wipe(Key);
        Wipe(Entropy);
        if Vault <> nil then
          Vault.WipeKey;
        Vault.Free;
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The 24 words of 32 random bytes, with spaces between them.
  function WordsOf(Env: PJNIEnv; This: jobject; AnEntropy: jbyteArray): jbyteArray; cdecl;
  var
    Entropy, Text: TBytes;
  begin
    Result := nil;
    Entropy := nil;
    Text := nil;
    try
      try
        Entropy := FromJava(Env, AnEntropy);
        Text := BytesOf(string.Join(' ', EntropyToWords(Entropy)));
        Result := ToJava(Env, Text);
      finally
        Wipe(Entropy);
        Wipe(Text);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  function WholeWord(Env: PJNIEnv; This: jobject; AWord: jbyteArray): jbyteArray; cdecl;
  begin
    Result := nil;
    try
      Result := ToJava(Env, BytesOf(CompleteWord(BytesToText(FromJava(Env, AWord)))));
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The key from the words as somebody typed them.
  function KeyWithWords(Env: PJNIEnv; This: jobject; AFile, AText: jbyteArray): jbyteArray; cdecl;
  var
    Text, Entropy: TBytes;
    Lock: TVaultLock;
    Index: integer;
    Problem: string;
  begin
    Result := nil;
    Lock := Default(TVaultLock);
    Text := nil;
    Entropy := nil;
    try
      try
        Text := FromJava(Env, AText);
        if not ReadRecoveryWords(BytesToText(Text), Entropy, Problem) then
          raise EVaultError.Create(Problem);
        Lock := ReadLock(FromJava(Env, AFile));
        Index := RecoveryKeyIndex(Lock);
        if Index < 0 then
          raise EVaultError.Create('This vault has no recovery words any more.');
        try
          UnlockWithKey(Lock, Index, RecoverySecret(Entropy));
        except
          on EVaultLocked do
            raise EVaultLocked.Create('These words do not open this vault. They may be older ones that were replaced.');
        end;
        Result := ToJava(Env, Lock.DataKey);
      finally
        Wipe(Text);
        Wipe(Entropy);
        Wipe(Lock.DataKey);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // Tells one lock from another without opening it: two vaults never have the
  // same, nor has one from before and after a new master password.
  function LockMark(Env: PJNIEnv; This: jobject; AFile: jbyteArray): jbyteArray; cdecl;
  begin
    Result := nil;
    try
      Result := ToJava(Env, BytesOf(BytesToHex(ReadLock(FromJava(Env, AFile)).KeySalt)));
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // For the meter, in lines: 0 to 100, the word for it, the power of two, and
  // how long 1000 graphics cards guess with Argon2id and with plain SHA-256.
  function Strength(Env: PJNIEnv; This: jobject; APassword: jbyteArray): jbyteArray; cdecl;
  const
    // as in frmnewmasterpasswordu.pas
    Cards = 1000;
    CardGuesses = 250;
    PlainGuesses = 2.2E10;
  var
    Password: TBytes;
    Text: string;
    Score, Bits: extended;
  begin
    Result := nil;
    Password := nil;
    try
      try
        Password := FromJava(Env, APassword);
        Text := BytesToText(Password);
        Score := CalculatePasswordStrength(Text);
        Bits := GuessBits(Text);
        Result := ToJava(Env, BytesOf(string.Join(#10, [IntToStr(Round(Score)), PasswordStrengthLabel(Score), IntToStr(Trunc(Bits)),
          GuessTime(Bits, Cards * CardGuesses), GuessTime(Bits, Cards * PlainGuesses)])));
      finally
        Wipe(Password);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // "123456 17 30": the code, the seconds it has left and how long one lasts. Empty for a secret that
  // is none.
  function Code(Env: PJNIEnv; This: jobject; ASecret: jbyteArray; Time: jlong): jbyteArray; cdecl;
  var
    Setup: TCodeSetup;
    Secret: TBytes;
    Answer: string;
  begin
    Result := nil;
    Answer := '';
    Secret := nil;
    Setup := Default(TCodeSetup);
    try
      try
        Secret := FromJava(Env, ASecret);
        if ReadCodeSetup(BytesToText(Secret), Setup) then
          Answer := CodeAt(Setup, Time) + ' ' + IntToStr(SecondsLeft(Setup, Time)) + ' ' + IntToStr(Setup.Period);
      finally
        Wipe(Secret);
        Wipe(Setup.Secret);
      end;
      Result := ToJava(Env, BytesOf(Answer));
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // From the desktop's generator. Choices has a bit for each of its boxes:
  // upper case, lower case, numbers, symbols, twice, and without look-alikes.
  function NewPassword(Env: PJNIEnv; This: jobject; Length: jint; Choices: jint; ASymbols: jbyteArray): jbyteArray; cdecl;

    function Chosen(Bit: integer): boolean;
    begin
      Result := (Choices shr Bit) and 1 = 1;
    end;

  begin
    Result := nil;
    try
      Result := ToJava(Env, BytesOf(CreateRandomPassword(BytesToText(FromJava(Env, ASymbols)), Length, Chosen(4), Chosen(3), Chosen(2), Chosen(0), Chosen(1), Chosen(5))));
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The passwords that deserve a change, the most pressing first: a line for
  // each with the ID, a space, and what is the matter.
  function Audit(Env: PJNIEnv; This: jobject; AFile, AKey: jbyteArray; Days: jint): jbyteArray; cdecl;
  var
    Key: TBytes;
    Vault: TVault;
    Item: TAuditItem;
    Text: string;
  begin
    Result := nil;
    Key := nil;
    Vault := nil;
    try
      try
        Key := FromJava(Env, AKey);
        Vault := VaultIn(FromJava(Env, AFile), Key);
        Text := '';
        for Item in AuditPasswords(Vault, Days) do
          Text := Text + Item.Entry.ID + ' ' + DescribeAudit(Item) + #10;
        Result := ToJava(Env, BytesOf(Text));
      finally
        Wipe(Key);
        if Vault <> nil then
          Vault.WipeKey;
        Vault.Free;
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The setups for one-time codes in the QR codes of a picture, one a line.
  // Gray has a byte for each point. Raises when there is another QR code, as
  // that is worth a word.
  function ScanCodes(Env: PJNIEnv; This: jobject; AGray: jbyteArray; Width, Height: jint): jbyteArray; cdecl;
  var
    Gray: TBytes;
    Seen: TStringArray;
    Found: TCodeLabels;
    Item: TCodeLabel;
    Skipped: integer;
    Text: string;
  begin
    Result := nil;
    Gray := nil;
    try
      try
        Gray := FromJava(Env, AGray);
        if (Width <= 0) or (Height <= 0) or (int64(Width) * Height <> Length(Gray)) then
          raise EVaultError.Create('The picture cannot be read.');
        Seen := ReadQRCodes(Gray, Width, Height);
        Found := ReadCodeList(string.Join(#10, Seen), Skipped);
        if (Seen <> nil) and (Found = nil) then
          if Skipped > 0 then
            raise EVaultError.Create('This kind of code is not one Agneta can make.')
          else
            raise EVaultError.Create('This QR code is not for one-time codes.');
        Text := '';
        for Item in Found do
          Text := Text + Item.Setup + #10;
        Result := ToJava(Env, BytesOf(Text));
      finally
        Wipe(Gray);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // What is in a LastPass export, in lines: logins, notes, and 1 when some text
  // has characters written like &amp;.
  function ExportFacts(Env: PJNIEnv; This: jobject; AnExport: jbyteArray): jbyteArray; cdecl;
  var
    Source: TBytes;
    Import: TLastPassImport;
  begin
    Result := nil;
    Source := nil;
    Import := TLastPassImport.Create;
    try
      try
        Source := FromJava(Env, AnExport);
        Import.ReadText(BytesToText(Source));
        Result := ToJava(Env, BytesOf(string.Join(#10, [IntToStr(Import.Count - Import.NoteCount), IntToStr(Import.NoteCount), IntToStr(Ord(Import.HasEntities))])));
      finally
        Wipe(Source);
        Import.Free;
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // Adds a LastPass export. The answer is a line with how many were added and how
  // many notes are a card or an address, the rows that deserve a look, an empty
  // line, and the file. It was opened again
  // and compared with the export field by field; a difference raises.
  function WithExport(Env: PJNIEnv; This: jobject; AFile, AKey, AnExport: jbyteArray; Decode: jboolean): jbyteArray; cdecl;
  var
    Key, Source, Data: TBytes;
    Vault, Check: TVault;
    Import: TLastPassImport;
    Differences: TStringList;
    Added: integer;
  begin
    Result := nil;
    Key := nil;
    Source := nil;
    Vault := nil;
    Check := nil;
    Import := TLastPassImport.Create;
    Differences := TStringList.Create;
    try
      try
        Key := FromJava(Env, AKey);
        Source := FromJava(Env, AnExport);
        Vault := VaultIn(FromJava(Env, AFile), Key);
        Import.ReadText(BytesToText(Source));
        Import.DecodeEntities := Decode <> 0;
        Added := Import.AddTo(Vault, Vault.LiveCount > 0);
        Inc(Vault.Revision);
        Data := Vault.Sealed;
        Check := VaultIn(Data, Key);
        Import.Compare(Check, Differences);
        if Differences.Count > 0 then
          raise EVaultError.CreateFmt('%d entries do not match the export, so nothing was added. The first one: %s', [Differences.Count, Differences[0]]);
        Result := ToJava(Env, Concat(BytesOf(IntToStr(Added) + ' ' + IntToStr(Import.Turned) + #10 + StringReplace(Import.Warnings.Text,
          LineEnding, #10, [rfReplaceAll]) + #10), Data));
      finally
        Wipe(Key);
        Wipe(Source);
        if Check <> nil then
          Check.WipeKey;
        Check.Free;
        if Vault <> nil then
          Vault.WipeKey;
        Vault.Free;
        Differences.Free;
        Import.Free;
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // How well a login fits a page; sitematch.pas has the rules.
  function Score(Env: PJNIEnv; This: jobject; APage, ASaved: jbyteArray): jint; cdecl;
  begin
    Result := 0;
    try
      Result := PhoneScore(BytesToText(FromJava(Env, APage)), BytesToText(FromJava(Env, ASaved)));
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // Lines of text for a card number: the brand, 1 when it can be right, the
  // number as it stands on the card, and the last four digits. Then for its
  // date, in any way of writing it: yyyy-mm or nothing, mm/yy, 1 when expired.
  function CardFacts(Env: PJNIEnv; This: jobject; ANumber, ADate: jbyteArray): jbyteArray; cdecl;
  var
    Number, Date, Stored: string;
    Year, Month: integer;
  begin
    Result := nil;
    try
      Number := CardDigits(BytesToText(FromJava(Env, ANumber)));
      Date := BytesToText(FromJava(Env, ADate));
      Stored := '';
      if ReadExpiry(Date, Year, Month) then
        Stored := Format('%.4d-%.2d', [Year, Month]);
      Result := ToJava(Env, BytesOf(string.Join(#10, [CardBrand(Number), IntToStr(Ord(CardNumberFits(Number))), CardGrouped(Number),
        CardMasked(Number), Stored, ExpiryText(Date), IntToStr(Ord(CardExpired(Date, Now)))])));
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // A new passkey for a site. Algorithms are the COSE numbers the site offers,
  // with commas. The answer has lines: the line for the entry, then base64url
  // of the credential ID, the authenticator data, the attestation object, the
  // public key, and the algorithm.
  function PasskeyNew(Env: PJNIEnv; This: jobject; ASite, AUser, AnAlgorithms: jbyteArray; Verified: jboolean): jbyteArray; cdecl;
  var
    Made: TNewPasskey;
    Algorithms: array of integer;
    Part: string;
  begin
    Result := nil;
    try
      Algorithms := nil;
      for Part in BytesToText(FromJava(Env, AnAlgorithms)).Split([',']) do
        Algorithms := Concat(Algorithms, [StrToIntDef(Trim(Part), 0)]);
      Made := NewPasskey(BytesToText(FromJava(Env, ASite)), FromJava(Env, AUser), Algorithms, Verified <> 0);
      Result := ToJava(Env, BytesOf(string.Join(#10, [Made.Line, Base64Url(Made.Passkey.ID), Base64Url(Made.AuthenticatorData),
        Base64Url(Made.AttestationObject), Base64Url(Made.PublicKey), IntToStr(Made.Passkey.Algorithm)])));
      Wipe(Made.Passkey.PrivateKey);
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // Signs in with the passkey of an entry. The answer has lines: the site,
  // then base64url of the credential ID, the user handle, the authenticator
  // data and the signature.
  function PasskeySign(Env: PJNIEnv; This: jobject; ALine, AHash: jbyteArray; Verified: jboolean): jbyteArray; cdecl;
  var
    Line: TBytes;
    Key: TPasskey;
    Signed: TPasskeySignature;
  begin
    Result := nil;
    Line := FromJava(Env, ALine);
    try
      try
        Key := ReadPasskeyLine(BytesToText(Line));
        Signed := SignWithPasskey(Key, FromJava(Env, AHash), Verified <> 0);
        Result := ToJava(Env, BytesOf(string.Join(#10, [Key.Site, Base64Url(Key.ID), Base64Url(Key.User), Base64Url(Signed.AuthenticatorData),
          Base64Url(Signed.Signature)])));
        Wipe(Key.PrivateKey);
      finally
        Wipe(Line);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // 1 when a page of Host may use passkeys of Site.
  function PasskeyFits(Env: PJNIEnv; This: jobject; ASite, AHost: jbyteArray): jint; cdecl;
  begin
    Result := 0;
    try
      Result := Ord(SiteFitsHost(BytesToText(FromJava(Env, ASite)), BytesToText(FromJava(Env, AHost))));
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // For the pairing.
  function KemKey(Env: PJNIEnv; This: jobject; ASeed: jbyteArray): jbyteArray; cdecl;
  var
    Seed: TBytes;
  begin
    Result := nil;
    Seed := nil;
    try
      try
        Seed := FromJava(Env, ASeed);
        Result := ToJava(Env, KemPublic(Seed));
      finally
        Wipe(Seed);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  function KemSecret(Env: PJNIEnv; This: jobject; ASeed, ASealed: jbyteArray): jbyteArray; cdecl;
  var
    Seed: TBytes;
  begin
    Result := nil;
    Seed := nil;
    try
      try
        Seed := FromJava(Env, ASeed);
        Result := ToJava(Env, KemReceive(Seed, FromJava(Env, ASealed)));
      finally
        Wipe(Seed);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // For a phone that calls another one: what KemSecret is the other side of.
  // The shared secret (32 bytes), then what goes to the phone that answers.
  function KemSendTo(Env: PJNIEnv; This: jobject; AKey: jbyteArray): jbyteArray; cdecl;
  var
    Shared, Sealed: TBytes;
  begin
    Result := nil;
    Shared := nil;
    try
      try
        KemSend(FromJava(Env, AKey), Shared, Sealed);
        Result := ToJava(Env, Concat(Shared, Sealed));
      finally
        Wipe(Shared);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The file with the changes of another copy of this vault in it, as
  // TVault.TakeChanges merges them. Own are the IDs (16 bytes each) of the
  // phones this one connected. One byte comes first: 0 when the copy had
  // nothing new and the file is the one given, 1 for a new file, 2 when the
  // copy has all of this one too and is returned as it came.
  function Merged(Env: PJNIEnv; This: jobject; AFile, AKey, ATheirs, AnOwn: jbyteArray): jbyteArray; cdecl;
  const
    IDSize = 16;
  var
    Data, Theirs, Own: TBytes;
    IDs: TOwnIDs;
    Lock: TVaultLock;
    Vault: TVault;
    I: integer;
    Same, IsChanged: boolean;
  begin
    Result := nil;
    Lock := Default(TVaultLock);
    Vault := TVault.Create('');
    try
      try
        Data := FromJava(Env, AFile);
        Theirs := FromJava(Env, ATheirs);
        Own := FromJava(Env, AnOwn);
        if Length(Own) mod IDSize <> 0 then
          raise EVaultError.Create('The list of phones is damaged.');
        IDs := nil;
        SetLength(IDs, Length(Own) div IDSize);
        for I := 0 to High(IDs) do
          IDs[I] := Copy(Own, I * IDSize, IDSize);
        Lock.DataKey := FromJava(Env, AKey);
        Vault.Lock := Lock;
        // raises when the key is not the one of this file
        Vault.TakeSealed(Data, '');
        IsChanged := Vault.TakeChanges(Theirs, IDs, Same);
        // their file as it is, so that both end up with the same bytes
        if Same then
          Result := ToJava(Env, Concat(TBytes.Create(2), Theirs))
        else if IsChanged then
        begin
          Inc(Vault.Revision);
          Result := ToJava(Env, Concat(TBytes.Create(1), Vault.Sealed));
        end
        else
          Result := ToJava(Env, Concat(TBytes.Create(0), Data));
      finally
        Vault.WipeKey;
        Vault.Free;
        Wipe(Lock.DataKey);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // Two files in one answer: four bytes for the length of the first, then both.
  function Both(const First, Second: TBytes): TBytes;
  var
    N: integer;
  begin
    N := Length(First);
    Result := Concat(TBytes.Create(byte(N shr 24), byte(N shr 16), byte(N shr 8), byte(N)), First, Second);
  end;

  // Shared groups; vaultstore.pas says what they are. What says which:
  // 1 a new group: the own file, its key, the name. Returns the own file with
  //   the group's key in it, and the group's file.
  // 2 keeps a group somebody gave: the own file, its key, the group as JSON
  //   with id, name and key. Returns the own file.
  // 3 lets go of a group: the own file, its key, the group's ID. Returns the own file.
  // 4 moves an entry: the file it is in, that file's key, the entry's ID, the
  //   file it goes to, that file's key. Returns both files.
  function Shared(Env: PJNIEnv; This: jobject; What: jint; AFile, AKey, AText, AOther, AOtherKey: jbyteArray): jbyteArray; cdecl;
  var
    Vault, Other: TVault;
    Key, OtherKey, GroupFile: TBytes;
    Text: string;
    Group: TSharedGroup;
    Entry: TVaultEntry;
    Json: TJSONData;
  begin
    Result := nil;
    Vault := nil;
    Other := nil;
    Key := nil;
    OtherKey := nil;
    Group := Default(TSharedGroup);
    try
      try
        Key := FromJava(Env, AKey);
        Vault := VaultIn(FromJava(Env, AFile), Copy(Key, 0, Length(Key)));
        Text := BytesToText(FromJava(Env, AText));
        case What of
          1:
          begin
            GroupFile := NewSharedVault(Text, Group);
            Vault.AddShared(Group);
            Inc(Vault.Revision);
            Result := ToJava(Env, Both(Vault.Sealed, GroupFile));
          end;
          2:
          begin
            Json := GetJSON(Text);
            try
              Group.ID := TJSONObject(Json).Strings['id'];
              Group.Name := TJSONObject(Json).Strings['name'];
              Group.Key := HexToBytes(TJSONObject(Json).Strings['key']);
            finally
              Json.Free;
            end;
            Vault.AddShared(Group);
            Inc(Vault.Revision);
            Result := ToJava(Env, Vault.Sealed);
          end;
          3:
          begin
            Vault.DropShared(Text);
            Inc(Vault.Revision);
            Result := ToJava(Env, Vault.Sealed);
          end;
          4:
          begin
            OtherKey := FromJava(Env, AOtherKey);
            Other := VaultIn(FromJava(Env, AOther), Copy(OtherKey, 0, Length(OtherKey)));
            if Vault.IsShared = Other.IsShared then
              raise EVaultError.Create('An entry moves between your own vault and a shared group.');
            Entry := Vault.Find(Text);
            if Entry = nil then
              raise EVaultError.Create('The entry is not there anymore.');
            // their files lie with the own vault and do not travel yet
            if Length(Entry.Attachments) > 0 then
              raise EVaultError.Create('An entry with attached files cannot be shared yet. Take the files out first.');
            Vault.MoveTo(Entry, Other);
            Inc(Vault.Revision);
            Inc(Other.Revision);
            Result := ToJava(Env, Both(Vault.Sealed, Other.Sealed));
          end;
          else
            raise EVaultError.Create('Not known.');
        end;
      finally
        if Vault <> nil then
        begin
          Vault.WipeKey;
          Vault.Free;
        end;
        if Other <> nil then
        begin
          Other.WipeKey;
          Other.Free;
        end;
        Wipe(Key);
        Wipe(OtherKey);
        Wipe(Group.Key);
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

type
  // The security key held to the phone, reached through KeyCard.exchange in
  // Kotlin, which sends one APDU over NFC.
  TJavaCard = class
  public
    Env: PJNIEnv;
    Card: jobject;
    Method: jmethodID;
    function Exchange(const Apdu: TBytes): TBytes;
  end;

  function TJavaCard.Exchange(const Apdu: TBytes): TBytes;
  var
    Arg: jvalue;
    Sent: jbyteArray;
    Answer: jobject;
  begin
    Sent := ToJava(Env, Apdu);
    Arg.l := Sent;
    Answer := Env^^.CallObjectMethodA(Env, Card, Method, @Arg);
    Env^^.DeleteLocalRef(Env, Sent);
    if Env^^.ExceptionCheck(Env) <> JNI_FALSE then
    begin
      Env^^.ExceptionClear(Env);
      Answer := nil;
    end;
    if Answer = nil then
      raise EFidoKey.Create('The key went away too soon. Hold it to the phone again, and keep it still until the vault opens.');
    Result := FromJava(Env, Answer);
    Env^^.DeleteLocalRef(Env, Answer);
  end;

  // How many security keys open the vault, times 2, plus 1 when one of them
  // wants its PIN.
  function SecurityKeys(Env: PJNIEnv; This: jobject; AFile: jbyteArray): jint; cdecl;
  var
    Lock: TVaultLock;
  begin
    Result := 0;
    try
      Lock := ReadLock(FromJava(Env, AFile));
      Result := SecurityKeyCount(Lock) * 2 + Ord(AnyKeyWantsPin(Lock));
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

  // The key to the entries, from a security key held to the phone. Pin is
  // empty for a key without one.
  function KeyWithSecurityKey(Env: PJNIEnv; This: jobject; AFile, APin: jbyteArray; ACard: jobject): jbyteArray; cdecl;
  var
    Lock: TVaultLock;
    Card: TJavaCard;
    Line: TNfcLine;
    PinBytes, Secret: TBytes;
    Pin, Words: string;
    Index, Tries: integer;
  begin
    Result := nil;
    Lock := Default(TVaultLock);
    Secret := nil;
    PinBytes := nil;
    Card := TJavaCard.Create;
    Line := TNfcLine.Create(@Card.Exchange);
    try
      try
        Card.Env := Env;
        Card.Card := ACard;
        Card.Method := Env^^.GetMethodID(Env, Env^^.GetObjectClass(Env, ACard), 'exchange', '([B)[B');
        if Card.Method = nil then
          raise EVaultError.Create('The phone app cannot reach the key.');
        Lock := ReadLock(FromJava(Env, AFile));
        PinBytes := FromJava(Env, APin);
        Pin := BytesToText(PinBytes);
        try
          Index := FindVaultKey(Lock, Line, Pin, Secret);
        except
          on E: EFidoKey do
          begin
            Words := E.Message;
            case E.Status of
              FidoWrongPin:
              begin
                Words := 'That is not the PIN of this security key.';
                try
                  Tries := PinTriesLeft(Line);
                  if Tries <= 3 then
                    Words := Words + Format(' It has %d tries left; after that it locks for good.', [Tries]);
                except
                  on Exception do ;
                end;
                raise EVaultLocked.Create(Words);
              end;
              $34: Words := 'The PIN was wrong three times in a row. Take the key away, hold it to the phone again and try once more.';
            end;
            raise EVaultError.Create(Words);
          end;
        end;
        if Index < 0 then
          raise EVaultLocked.Create('This security key does not open this vault.');
        UnlockWithKey(Lock, Index, Secret);
        Result := ToJava(Env, Lock.DataKey);
      finally
        Wipe(Secret);
        Wipe(PinBytes);
        Pin := '';
        Wipe(Lock.DataKey);
        Line.Free;
        Card.Free;
      end;
    except
      on E: Exception do
        Fail(Env, E);
    end;
  end;

exports
  SealFile Name 'Java_us_tonystone_agneta_Vault_sealFile',
  OpenFile Name 'Java_us_tonystone_agneta_Vault_openFile',
  Audit Name 'Java_us_tonystone_agneta_Vault_audit',
  ScanCodes Name 'Java_us_tonystone_agneta_Vault_scanCodes',
  ExportFacts Name 'Java_us_tonystone_agneta_Vault_exportFacts',
  WithExport Name 'Java_us_tonystone_agneta_Vault_withExport',
  NewVault Name 'Java_us_tonystone_agneta_Vault_newVault',
  WithMaster Name 'Java_us_tonystone_agneta_Vault_withMaster',
  WithWords Name 'Java_us_tonystone_agneta_Vault_withWords',
  WordsOf Name 'Java_us_tonystone_agneta_Vault_wordsOf',
  WholeWord Name 'Java_us_tonystone_agneta_Vault_wholeWord',
  KeyWithWords Name 'Java_us_tonystone_agneta_Vault_keyWithWords',
  LockMark Name 'Java_us_tonystone_agneta_Vault_lockMark',
  Strength Name 'Java_us_tonystone_agneta_Vault_strength',
  CardFacts Name 'Java_us_tonystone_agneta_Vault_cardFacts',
  Score Name 'Java_us_tonystone_agneta_Vault_score',
  KemKey Name 'Java_us_tonystone_agneta_Vault_kemPublic',
  KemSecret Name 'Java_us_tonystone_agneta_Vault_kemReceive',
  KemSendTo Name 'Java_us_tonystone_agneta_Vault_kemSendTo',
  Merged Name 'Java_us_tonystone_agneta_Vault_merged',
  Shared Name 'Java_us_tonystone_agneta_Vault_shared',
  NewPassword Name 'Java_us_tonystone_agneta_Vault_newPassword',
  KeyWithSecret Name 'Java_us_tonystone_agneta_Vault_keyWithSecret',
  KeyWithPassword Name 'Java_us_tonystone_agneta_Vault_keyWithPassword',
  Open Name 'Java_us_tonystone_agneta_Vault_open',
  Changed Name 'Java_us_tonystone_agneta_Vault_changed',
  WithComputer Name 'Java_us_tonystone_agneta_Vault_withComputer',
  Code Name 'Java_us_tonystone_agneta_Vault_code',
  PasskeyNew Name 'Java_us_tonystone_agneta_Vault_passkeyNew',
  PasskeySign Name 'Java_us_tonystone_agneta_Vault_passkeySign',
  PasskeyFits Name 'Java_us_tonystone_agneta_Vault_passkeyFits',
  SecurityKeys Name 'Java_us_tonystone_agneta_Vault_securityKeys',
  KeyWithSecurityKey Name 'Java_us_tonystone_agneta_Vault_keyWithSecurityKey';

begin
  // An exception would otherwise note the calls that led to it, and that walk
  // goes on into Android's own code above ours, where it can read anywhere.
  RaiseMaxFrameCount := 0;
end.
