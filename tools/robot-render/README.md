Renders `Robot.imageset/robot.heic` from the CAD with a small Metal path tracer. Export the whole robot as `robot.stl` (mm) into this folder, then:

    swiftc -O parts.swift -o parts && ./parts          # splits it into parts
    swiftc -O pt.swift -o pt && ./pt robot.png 2000 1600 3500 real

Materials are picked by each part's size and place (the list in pt.swift), so a new robot needs new rules. Don't commit the STL.

Then shrink it for the two apps:

    sips -s format heic -s formatOptions 80 robot.png --out robot.heic                 # iPhone: Robot.imageset
    cwebp -q 88 -alpha_q 90 -m 6 robot.png -o robot.webp                                # Android: res/drawable-nodpi, plus
    ffmpeg -i robot.png -vf "format=rgba,premultiply=inplace=1,scale=250:200:flags=area,gblur=sigma=5:planes=15,unpremultiply=inplace=1" blur.png
    cwebp -q 90 blur.png -o robot_blur.webp                                             # what its frosted glass shows
