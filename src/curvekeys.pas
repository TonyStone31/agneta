unit CurveKeys;

{$mode ObjFPC}{$H+}

// Keys on the curve P-256, for two sides that agree on a secret, and for
// signatures (ES256 in WebAuthn).

interface

uses
  Classes, SysUtils;

type
  ECurveKey = class(Exception);

const
  // 4, x and y
  CurvePointSize = 65;
  CurveNumberSize = 32;

// A new private key, and its point for the other side.
procedure NewCurveKeys(out PrivateKey, Point: TBytes);
// What both sides get, each from its own private key and the point of the
// other. Raises ECurveKey for a point that is not on the curve.
function CurveSecret(const PrivateKey, Point: TBytes): TBytes;
// ECDSA with SHA-256 of Message, in DER as WebAuthn sends it.
function CurveSign(const PrivateKey, Message: TBytes): TBytes;
function CurveVerify(const Point, Message, Signature: TBytes): boolean;
// The point of a private key.
function CurvePoint(const PrivateKey: TBytes): TBytes;

implementation

uses
  VaultCrypt, ClpBigInteger, ClpIECCommon, ClpIX9ECAsn1Objects, ClpECNamedCurveTable, ClpECParameters, ClpIECParameters, ClpECGenerators,
  ClpIECGenerators, ClpIAsymmetricCipherKeyPair, ClpECDHBasicAgreement, ClpIECDHBasicAgreement, ClpBigIntegerUtilities, ClpISigner,
  ClpSignerUtilities;

var
  Domain: IECDomainParameters;

function Curve: IECDomainParameters;
var
  X9: IX9ECParameters;
begin
  if Domain = nil then
  begin
    X9 := TECNamedCurveTable.GetByName('secp256r1');
    Domain := TECDomainParameters.Create(X9.Curve, X9.G, X9.N, X9.H);
  end;
  Result := Domain;
end;

procedure NewCurveKeys(out PrivateKey, Point: TBytes);
var
  Maker: IECKeyPairGenerator;
  Pair: IAsymmetricCipherKeyPair;
begin
  Maker := TECKeyPairGenerator.Create('ECDH');
  Maker.Init(TECKeyGenerationParameters.Create(Curve, SecureRng) as IECKeyGenerationParameters);
  Pair := Maker.GenerateKeyPair;
  PrivateKey := TBigIntegerUtilities.AsUnsignedByteArray(CurveNumberSize, (Pair.Private as IECPrivateKeyParameters).D);
  Point := (Pair.Public as IECPublicKeyParameters).Q.GetEncoded(False);
end;

function CurveSecret(const PrivateKey, Point: TBytes): TBytes;
var
  Agreement: IECDHBasicAgreement;
  Theirs: IECPublicKeyParameters;
begin
  if (Length(Point) <> CurvePointSize) or (Point[0] <> 4) then
    raise ECurveKey.Create('The key from the other side is not a point.');
  try
    // refuses a point that is not on the curve
    Theirs := TECPublicKeyParameters.Create('ECDH', Curve.Curve.DecodePoint(Point), Curve);
    Agreement := TECDHBasicAgreement.Create;
    Agreement.Init(TECPrivateKeyParameters.Create('ECDH', TBigInteger.Create(1, PrivateKey), Curve) as IECPrivateKeyParameters);
    Result := TBigIntegerUtilities.AsUnsignedByteArray(CurveNumberSize, Agreement.CalculateAgreement(Theirs));
  except
    on E: Exception do
      raise ECurveKey.Create('The key from the other side is not on the curve.');
  end;
end;

function PrivateOf(const PrivateKey: TBytes): IECPrivateKeyParameters;
begin
  Result := TECPrivateKeyParameters.Create('ECDSA', TBigInteger.Create(1, PrivateKey), Curve);
end;

function CurveSign(const PrivateKey, Message: TBytes): TBytes;
var
  Signer: ISigner;
begin
  Signer := TSignerUtilities.GetSigner('SHA-256withECDSA');
  Signer.Init(True, PrivateOf(PrivateKey));
  Signer.BlockUpdate(Message, 0, Length(Message));
  Result := Signer.GenerateSignature;
end;

function CurveVerify(const Point, Message, Signature: TBytes): boolean;
var
  Signer: ISigner;
begin
  try
    Signer := TSignerUtilities.GetSigner('SHA-256withECDSA');
    Signer.Init(False, TECPublicKeyParameters.Create('ECDSA', Curve.Curve.DecodePoint(Point), Curve) as IECPublicKeyParameters);
    Signer.BlockUpdate(Message, 0, Length(Message));
    Result := Signer.VerifySignature(Signature);
  except
    on E: Exception do
      Result := False;
  end;
end;

function CurvePoint(const PrivateKey: TBytes): TBytes;
begin
  Result := Curve.G.Multiply(TBigInteger.Create(1, PrivateKey)).Normalize.GetEncoded(False);
end;

end.
