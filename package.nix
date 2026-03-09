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
    ];
  };

  nativeBuildInputs = [ gcc ];
  buildInputs = [ onnxruntime ];

  buildPhase = ''
    mkdir -p bin obj

    # Common flags
    CXXFLAGS='-std=c++17 -Ofast -fopenmp -DNDEBUG -DPV_MATE_SEARCH -DWIN_TYPE_DOUBLE -DMATE_SEARCH_DEPTH=5 -DTHREAD_POOL -DHAVE_SSE4 -DHAVE_SSE42 -DHAVE_BMI2 -DHAVE_AVX2 -msse4.2 -mbmi2 -mavx2 -DONNXRUNTIME'
    INCLUDES='-Iusi -Icppshogi -Iusi_onnxruntime -I${onnxruntime}/include/onnxruntime'
    LDFLAGS='-lpthread -lonnxruntime -flto'

    # Sources
    CPPSHOGI_SOURCES='bitboard.cpp book.cpp common.cpp cppshogi.cpp generateMoves.cpp hand.cpp init.cpp move.cpp mt64bit.cpp position.cpp search.cpp square.cpp usi.cpp dtype.cpp'
    USI_SOURCES='main.cpp dfpn.cpp Message.cpp UctSearch.cpp Node.cpp PvMateSearch.cpp'

    echo 'Compiling cppshogi...'
    for f in $CPPSHOGI_SOURCES; do
      g++ $CXXFLAGS $INCLUDES -c cppshogi/$f -o obj/''${f%.cpp}.o
    done

    echo 'Compiling usi...'
    cd usi
    for f in $USI_SOURCES; do
      g++ $CXXFLAGS $INCLUDES -I../cppshogi -I../usi_onnxruntime -c $f -o ../obj/''${f%.cpp}.o
    done

    echo 'Compiling nn_onnxruntime...'
    g++ $CXXFLAGS $INCLUDES -I../cppshogi -c ../usi_onnxruntime/nn_onnxruntime.cpp -o ../obj/nn_onnxruntime.o

    cd ..
    echo 'Linking...'
    g++ -o bin/usi obj/*.o $LDFLAGS $CXXFLAGS
  '';

  installPhase = ''
    mkdir -p $out/bin
    cp bin/usi $out/bin/hcpu_shogi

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
