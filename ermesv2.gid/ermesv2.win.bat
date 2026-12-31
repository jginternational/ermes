@ECHO OFF

REM GiD runs this file with its own interpreter: only a few commands are allowed,
REM and the modifiers like %~1 are not.
REM
REM ProblemName     = %1
REM ProblemPath     = %2
REM ProblemTypePath = %3

REM OutputFile: "%2\%1.info"

del "%2\%1.info"
del "%2\%1.flavia.res"
del "%2\%1.post.res"
del "%2\%1.post.msh"

"%3\exec\win\ERMES_20.0.6.exe" "%1" > "%2\%1.info"
