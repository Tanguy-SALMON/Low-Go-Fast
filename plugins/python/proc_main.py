

# stand-alone form of a plugin, appended to its source by make.sh: one line of closes in, one value out
if __name__ == '__main__':
    import sys
    for line in sys.stdin:
        print(repr(float(evaluate([float(x) for x in line.split()]))), flush=True)
