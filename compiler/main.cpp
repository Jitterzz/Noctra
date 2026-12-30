// gscc: turns a Black Ops III script into the form the PS4 version 1.33 runs.
//   gscc <in.gsc> <out.gscc>
//
// The compiler itself is Loadstone's, by Tazhys (GPL-3.0), which builds on xensik's
// gsc-tool. This file only gives it a command line. See SOURCE.md next to it.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "stdinc.hpp"
#include "t6/t6.hpp"
#include "t7/t7_compiler.hpp"

#include <fstream>
#include <iostream>
#include <iterator>

int main(int argc, char** argv)
{
    if (argc != 3)
    {
        std::cerr << "gscc <in.gsc> <out.gscc>\n";
        return 2;
    }

    try
    {
        std::ifstream in(argv[1], std::ios::binary);
        if (!in)
            throw std::runtime_error(std::string("can't open ") + argv[1]);

        std::vector<std::uint8_t> const source((std::istreambuf_iterator<char>(in)), {});

        // sets up the token storage that the shared parser uses
        xsk::arc::t6::context context(xsk::arc::t6::platform::ps4);
        context.init(xsk::arc::build::prod, [](std::string const& file) -> std::vector<std::uint8_t> {
            throw std::runtime_error("can't read '" + file + "'");
        });

        // the game script that Noctra stands in for
        std::string const name = "scripts/shared/duplicaterender_mgr.gsc";
        auto const object = xsk::arc::t7::compile(name, source.data(), source.size());

        std::ofstream out(argv[2], std::ios::binary);
        out.write(reinterpret_cast<char const*>(object.data()), static_cast<std::streamsize>(object.size()));
        if (!out)
            throw std::runtime_error(std::string("can't write ") + argv[2]);

        std::cout << argv[2] << ": " << object.size() << " bytes\n";
        return 0;
    }
    catch (std::exception const& e)
    {
        std::cerr << e.what() << "\n";
        return 1;
    }
}
