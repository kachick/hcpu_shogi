{
  lib,
  stdenv,
  gcc,
  onnxruntime,
  fetchzip,
  runCommand,
}:

let
  version = "20230224";
  model = fetchzip {
    url = "https://github.com/toame/hcpu_shogi/releases/download/${version}/model-${version}.zip";
    hash = "sha256-Lptn2gQibEOf/qY5LO3V07o2RbImbsfCmtJUyh3kAEU=";
  };
in
stdenv.mkDerivation (finalAttrs: {
  pname = "hcpu-shogi";
  inherit version;

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./cppshogi
      ./usi
      ./usi_onnxruntime
      ./Makefile.onnx
    ];
  };

  nativeBuildInputs = [ gcc ];
  buildInputs = [ onnxruntime ];

  env.NIX_CFLAGS_COMPILE = "-I${onnxruntime}/include/onnxruntime";

  buildPhase = ''
    runHook preBuild
    make -f Makefile.onnx -j$NIX_BUILD_CORES
    runHook postBuild
  '';

  installPhase = ''
    mkdir -p $out/bin
    cp bin/hcpu_shogi $out/bin/hcpu_shogi

    mkdir -p $out/share/hcpu-shogi
    cp ${model}/model_${version}.onnx $out/share/hcpu-shogi/
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    # Test USI command
    echo 'usi' | $out/bin/hcpu_shogi | grep -q 'usiok'

    # Test isready with model
    (
      echo "setoption name DNN_Model value $out/share/hcpu-shogi/model_${version}.onnx"
      echo 'isready'
    ) | $out/bin/hcpu_shogi | grep -q 'readyok'
  '';

  passthru.tests = {
    search =
      runCommand "${finalAttrs.pname}-test-search"
        {
          nativeBuildInputs = [ finalAttrs.finalPackage ];
        }
        ''
          # Test if the engine can actually generate a move
          (
            echo "setoption name DNN_Model value ${finalAttrs.finalPackage}/share/hcpu-shogi/model_${version}.onnx"
            echo 'isready'
            echo 'position startpos'
            echo 'go movetime 1000'
            sleep 2
            echo 'quit'
          ) | hcpu_shogi | tee $out | grep -q 'bestmove'
        '';
  };

  meta = {
    description = "USI shogi engine with ONNX Runtime support";
    homepage = "https://github.com/toame/hcpu_shogi";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux ++ lib.platforms.windows;
    mainProgram = "hcpu_shogi";
    maintainers = [ lib.maintainers.kachick ];
  };
})
