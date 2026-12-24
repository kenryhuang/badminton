"""Rest-pose contours in metres. Limb stations run down the bone.

Positive u points outwards on either side, positive z towards the front.
Keep the sculpt in this frame so twisting a limb carries its landmarks.
"""
from math import exp


def bulge(x,center,radius):
    return exp(-((x-center)/radius)**2)


def profile(rows):
    """Cubic midpoints with slopes measured over the actual station spacing."""
    result=[]
    for i,(a,b) in enumerate(zip(rows,rows[1:])):
        p=rows[max(i-1,0)]
        q=rows[min(i+2,len(rows)-1)]
        span=b[0]-a[0]
        result.append(a)
        result.append(tuple((u+v)*.5+span/8*((v-lo)/(b[0]-p[0])-(hi-u)/(q[0]-a[0]))
                            for lo,u,v,hi in zip(p,a,b,q)))
    return result+[rows[-1]]


# Drop, half-width, half-depth, lateral offset, anterior offset.
ARM=[
    (.112,.052,.054,0,0),(.125,.055,.058,0,0),(.148,.056,.058,0,0),
    (.166,.055,.057,-.001,0),(.188,.053,.057,-.002,0),
    (.209,.051,.055,-.002,.001),(.228,.049,.053,-.002,.002),
    (.248,.046,.050,-.001,.002),(.267,.043,.046,0,.002),
    (.286,.040,.042,.001,.001),(.303,.038,.039,.001,0),
    (.318,.037,.038,0,-.001),(.330,.037,.037,0,-.002),
    (.340,.037,.037,0,-.002),(.351,.038,.038,0,-.001),
    (.365,.039,.040,.001,0),(.380,.040,.042,.002,.001),
    (.399,.0395,.043,.002,.002),(.418,.0395,.043,.002,.002),
    (.438,.0385,.042,.002,.002),(.458,.037,.041,.001,.002),
    (.485,.034,.038,0,.001),(.508,.032,.034,0,0),
    (.533,.030,.031,0,0),(.561,.029,.029,0,0)]


def arm(u,y,z):
    front=max(0,z/.054)
    back=max(0,-z/.054)
    # The long biceps head descends into a much narrower distal tendon.
    line=-.006-.12*(y-.22)
    z+=front*(.010*bulge(y,.216,.051)*bulge(u,line,.032)
              +.003*bulge(y,.295,.039)*bulge(u,-.009,.012)
              -.002*bulge(y,.330,.014)*bulge(u,0,.023))
    z-=back*(.008*bulge(y,.186,.059)*bulge(u,.012,.036)
             +.004*bulge(y,.248,.048)*bulge(u,-.016,.022)
             +.005*bulge(y,.340,.021)*bulge(u,-.003,.020))
    # The elbow is widest across the epicondyles. The ridge from the
    # outer upper arm crosses diagonally towards the thumb side.
    u+=.004*bulge(u,.043,.020)*bulge(y,.254,.054)
    u+=.002*bulge(u,.037,.014)*bulge(y,.335,.019)
    u-=.004*bulge(u,-.037,.014)*bulge(y,.330,.017)
    ridge=bulge(u,.039-.14*(y-.385),.022)*bulge(y,.399,.080)
    u+=.0026*ridge
    z+=front*(.003*ridge+.0024*bulge(y,.402,.064)*bulge(u,-.025,.025))
    # Leave a straighter edge along the ulna below the muscle belly.
    u-=.002*bulge(u,-.035,.016)*bulge(y,.462,.059)
    z-=back*.0025*bulge(u,.010,.017)*bulge(y,.435,.064)
    return u,y,z


# The wrist starts under the sweatband, in the forearm's own frame.
WRIST=[
    (.196,.032,.034,0,0),(.227,.029,.028,0,0),(.249,.028,.025,0,0),
    (.263,.028,.024,0,0),(.276,.029,.024,0,0),(.290,.031,.025,0,0),
    (.308,.030,.026,0,0)]


def wrist(u,y,z):
    u+=.002*bulge(u,.027,.012)*bulge(y,.271,.013)
    u-=.003*bulge(u,-.027,.011)*bulge(y,.262,.011)
    z-=max(0,-z/.025)*.0015*bulge(u,.006,.008)*bulge(y,.279,.029)
    return u,y,z


LEG=[
    (.163,.089,.096,-.005,0),(.184,.094,.101,-.005,.002),
    (.211,.093,.099,-.005,.003),(.235,.089,.095,-.005,.004),
    (.258,.085,.090,-.005,.005),(.280,.079,.085,-.004,.005),
    (.304,.073,.079,-.003,.005),(.325,.067,.073,-.002,.004),
    (.342,.062,.068,-.001,.004),(.358,.058,.063,0,.004),
    (.373,.055,.059,0,.004),(.387,.054,.057,0,.003),
    (.399,.054,.056,0,.003),(.411,.054,.055,0,.002),
    (.424,.053,.054,0,.001),(.439,.052,.054,0,-.001),
    (.454,.051,.055,0,-.003),(.476,.052,.057,0,-.007),
    (.495,.052,.058,0,-.009),(.517,.053,.059,-.001,-.011),
    (.538,.053,.059,-.002,-.012),(.558,.052,.058,-.002,-.013),
    (.580,.050,.055,-.002,-.013),(.606,.046,.050,-.001,-.012),
    (.632,.041,.045,0,-.010),(.655,.038,.041,0,-.009),
    (.680,.036,.039,0,-.007)]


def leg(u,y,z):
    front=max(0,z/.077)
    back=max(0,-z/.073)
    # The medial teardrop meets the patella below the lateral sweep.
    inner=bulge(u,-.045,.030)*bulge(y,.347,.039)
    outer=bulge(u,.064,.034)*bulge(y,.277,.067)
    u+=.006*outer-.006*inner
    z+=front*(.010*inner+.009*outer+.005*bulge(u,.006,.032)*bulge(y,.276,.061))
    # Broad, shallow kneecap with two femoral condyles on either side;
    # the patellar tendon narrows down to the tibial tuberosity.
    cap=bulge(u,0,.032)*bulge(y,.398,.026)
    z+=front*(.008*cap+.003*bulge(u,-.003,.016)*bulge(y,.433,.029))
    u+=.003*bulge(u,.052,.016)*bulge(y,.395,.024)
    u-=.003*bulge(u,-.052,.016)*bulge(y,.390,.025)
    # Paired hamstring tendons frame the hollow behind the knee.
    z-=back*(.005*bulge(abs(u),.033,.019)*bulge(y,.354,.046)
             -.003*bulge(u,0,.030)*bulge(y,.409,.024))
    # Higher outside calf head, longer inside head and an anterior
    # tibial edge that stays almost straight down to the sock.
    u+=.0025*bulge(u,.049,.026)*bulge(y,.518,.058)
    u-=.003*bulge(u,-.047,.027)*bulge(y,.551,.067)
    z-=back*(.004*bulge(u,-.023,.033)*bulge(y,.550,.073)
             +.003*bulge(u,.024,.031)*bulge(y,.521,.062))
    z+=front*bulge(y,.536,.084)*(.005*bulge(u,-.010,.017)+.003*bulge(u,.027,.020))
    return u,y,z


# Sock coordinates start at the knee joint. Team stripes share the
# underlying surface to avoid sliding or intersecting during push-off.
SOCK=[
    (.227,.044,.048,0,-.010),(.229,.047,.052,0,-.010),
    (.233,.047,.052,0,-.010),(.238,.046,.051,0,-.010),
    (.248,.0445,.049,0,-.009),(.258,.043,.047,0,-.009),
    (.268,.041,.045,0,-.008),(.281,.039,.043,0,-.007),
    (.300,.036,.040,0,-.006),(.320,.033,.038,0,-.005),
    (.340,.031,.036,0,-.004),(.357,.031,.036,0,-.004),
    (.374,.032,.037,0,-.004),(.389,.034,.040,0,-.003),
    (.403,.036,.043,0,-.002),(.421,.037,.046,0,0)]


def ankle(u,y,z):
    # The outside ankle bone sits lower. Keep a small, firm Achilles
    # ridge between the hollows above the heel counter.
    u+=.005*bulge(u,.032,.015)*bulge(y,.390,.017)
    u-=.004*bulge(u,-.032,.014)*bulge(y,.375,.016)
    z-=max(0,-z/.041)*bulge(y,.353,.046)*(
        .004*bulge(u,0,.010)-.003*bulge(abs(u),.018,.009))
    return u,y,z
