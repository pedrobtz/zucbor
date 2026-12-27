# msgpack_map labels its keys unambiguously, whatever the options (#75)

    Code
      print(m)
    Output
      <msgpack_map: 24 entries>
      [[1]]
      [1] TRUE
      [["1"]]
      [1] TRUE
      [[0.30000000000000004]]
      [1] TRUE
      [[0.3]]
      [1] TRUE
      [[123456789.123]]
      [1] TRUE
      [[1e-20]]
      [1] TRUE
      [[9223372036854775808]]
      [1] TRUE
      [[1e+300]]
      [1] TRUE
      [[-0]]
      [1] TRUE
      [[NaN]]
      [1] TRUE
      [[-Inf]]
      [1] TRUE
      [["a\nb"]]
      [1] TRUE
      [["q\"\\"]]
      [1] TRUE
      [["\u202e"]]
      [1] TRUE
      [[NA]]
      [1] TRUE
      [[NULL]]
      [1] TRUE
      [[TRUE]]
      [1] TRUE
      [[18446744073709551615]]
      [1] TRUE
      [[ext(5, h'01')]]
      [1] TRUE
      [[h'00ff']]
      [1] TRUE
      [[[1]]]
      [1] TRUE
      [[[1.5, 2]]]
      [1] TRUE
      [[{"a": 1, "b": "x"}]]
      [1] TRUE
      [[{2: "y"}]]
      [1] TRUE

