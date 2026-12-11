import psycopg2
from psycopg2.extensions import connection as PGConnection
from pgvector.psycopg2 import register_vector
from psycopg2.extras import execute_values
import numpy as np

import umap
import hdbscan


def get_db_connection( 
    host: str = 'localhost',
    port: int = 5432,
    dbname: str = "second_brain",
    user: str = "postgres",
    password: str = "test_case",
                   
) -> PGConnection:
    return  psycopg2.connect(
        host=host,
        port=port,
        dbname=dbname,
        user=user,
        password=password,
    )




def reduce_dimensionality_umap(conn):
    # load all the embeddings from the documents table
    cur = conn.cursor()
    register_vector(conn)      
    cur.execute( " select d.id, d.embedding from documents d where embedding is not null")
    rows = cur.fetchall()
    print( f"There are {len( rows )} documents to pass to umap ... ")
    
    ids = [r[0] for r in rows]
    vectors = np.stack([np.frombuffer(r[1], dtype=np.float32) for r in rows])
    print(f"matrix shape: {vectors.shape}")  # should be (33, 384)

    reducer = umap.UMAP(
        n_components=2,
        n_neighbors=5,
        min_dist=0.1,
        metric='cosine'
    )
    embedding_2d = reducer.fit_transform(vectors)
    print(f"reduced shape: {embedding_2d.shape}")  
    cur.execute( "delete from document_coordinates")
    for id, data in zip( ids, embedding_2d ):
        cur.execute("insert into document_coordinates ( document_id, x, y ) values ( %s , %s , %s )" , ( id, float(data[0]), float(data[1] ), ))
    cur.close()
    conn.commit()

def cluster_points( conn ):
    cur = conn.cursor()
    
    cur.execute( "select document_id, x, y from document_coordinates " )
    rows = cur.fetchall()
    
    ids = [ r[0] for r in rows ]
    points = [ ( r[1],r[2]) for r in rows ]
    
    
    clusterer = hdbscan.HDBSCAN()
    clusterer.fit( points )
    
    cur.execute( "delete from document_categories" )
    cur.execute( "delete from categories" )
    
    for label_id in set(clusterer.labels_):
        print( f"{label_id} of type {type(label_id)}")
        cur.execute( "insert into categories ( id ) values ( %s ) ", (int(label_id),))
        
    for id, label in zip( ids,clusterer.labels_ ):
        cur.execute( " insert into document_categories ( document_id , category_id ) values (%s,%s)",(id,int(label),))
    conn.commit()
    cur.close()


#####################################################################


if __name__ == "__main__":
    print( "running group operations, assumes that all the embeddings have been calculated for all the pages and documents." )
    
    conn = get_db_connection()    

    reduce_dimensionality_umap(conn)
    cluster_points( conn )

    conn.close()
